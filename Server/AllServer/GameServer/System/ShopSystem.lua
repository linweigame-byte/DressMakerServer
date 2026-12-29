local skynet = require "skynet"
local oo = require "Class"
local pb = require "pb"
local errorInfo = require "ErrorInfo"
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

function ShopSystem:PurchaseAccessory(player, c2sData, s2cData)
    local request = pb.decode("C2SPurchaseAccessory", c2sData.data)
    local id = request.accessoryId
    local amount = math.tointeger(request.amount)
    if not id or id == "" or not amount or amount < 1 or amount > 10 then -- 这里暂时限制购买上限是10
        s2cData.code = errorInfo.ErrorCode.ErrRequestParam
        return
    end

    local accessory = skynet.server.gameConfig:GetPlayerAllCfg(player, "Accessory")[id]
    local unitCost = accessory and math.tointeger(accessory.cost)
    if not unitCost or unitCost < 0 then
        s2cData.code = errorInfo.ErrorCode.NoExistCfg
        return
    end
    if not player.gameData.shopSave.allUnlockedAccessories[id] then
        s2cData.code = errorInfo.ErrorCode.ProductLocked
        return
    end

    local resource = skynet.server.resourceSystem
    local storage = skynet.server.storageSystem
    local coin = resource:GetCoin(player)
    local cost = unitCost * amount
    if coin < cost then
        s2cData.code = errorInfo.ErrorCode.CoinNotEnough
        return
    end

    -- 所有校验通过后连续完成扣款和入库。
    if cost > 0 then
        coin = resource:ReduceCoin(player, cost)
    end
    local ownedAmount = storage:AddAccessory(player, id, amount)
    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CPurchaseAccessory", {
        accessoryId = id,
        ownedAmount = ownedAmount,
        coin = coin
    })
end

skynet.server.shopSystem = ShopSystem
return ShopSystem
