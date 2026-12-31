local skynet = require "skynet"
local oo = require "Class"
local pb = require "pb"
local errorInfo = require "ErrorInfo"
local ItemTypeConst = require "ItemTypeConst"
local ResourceSystem = oo.class()

-- 资源字典统一使用 [ItemTypeConst 中的字符串 ID] = 数量，存档字段只在本系统内转换。
local itemFields = {
    [ItemTypeConst.Coin] = "coin"
}
local maxAmount = 2147483647 -- 登录和购买回包使用 int32

-- 写入的是最终余额，不能把发放量或消耗量直接覆盖到存档中。
local function applyBalances(save, balances)
    for itemId, balance in pairs(balances) do
        save[itemFields[itemId]] = balance
    end
end

function ResourceSystem:InitPlayer(player)
    local save = player.gameData.resourceSave
    if save.isEverInit then
        return
    end

    local config = skynet.server.gameConfig:GetPlayerAllCfg(player, "SValue")
    local coin = math.tointeger(config.initCoin)
    assert(coin and coin >= 0, "初始金币配置无效")
    applyBalances(save, {
        [ItemTypeConst.Coin] = self:GetCoin(player) + coin
    })
    save.isEverInit = true
end

function ResourceSystem:GetItem(player, itemId)
    return player.gameData.resourceSave[itemFields[itemId]]
end

-- 预查和实际增减共用校验。预查只判断是否足够，实际操作才记录待写入的余额。
local function validateItems(save, items, direction, balances)
    if type(items) ~= "table" or next(items) == nil then
        return false
    end

    for itemId, quantity in pairs(items) do
        local current = save[itemFields[itemId]]
        -- 数量必须是正整数，避免 math.tointeger 将数字字符串也当作有效数量。
        local amount = type(quantity) == "number" and math.tointeger(quantity)
        if not current or not amount or amount <= 0 or amount > maxAmount then
            return false
        end

        local balance = current + direction * amount
        if balance < 0 or balance > maxAmount then
            return false
        end
        if balances then
            balances[itemId] = balance
        end
    end
    return true
end

function ResourceSystem:HasEnoughItems(player, items)
    return validateItems(player.gameData.resourceSave, items, -1)
end

local function changeItems(save, items, direction)
    local balances = {}
    if not validateItems(save, items, direction, balances) then
        return nil
    end

    -- 整批通过后统一写入，任一项失败都不会改变玩家存档。
    applyBalances(save, balances)
    return balances
end

function ResourceSystem:AddItems(player, items)
    return changeItems(player.gameData.resourceSave, items, 1)
end

function ResourceSystem:ReduceItems(player, items)
    return changeItems(player.gameData.resourceSave, items, -1)
end

-- 单项调用仍返回数量，调用方无需从资源字典中取值。
function ResourceSystem:AddItem(player, itemId, amount)
    if not itemFields[itemId] then
        return nil
    end
    local balances = self:AddItems(player, {
        [itemId] = amount
    })
    return balances and balances[itemId]
end

function ResourceSystem:ReduceItem(player, itemId, amount)
    if not itemFields[itemId] then
        return nil
    end
    local balances = self:ReduceItems(player, {
        [itemId] = amount
    })
    return balances and balances[itemId]
end

function ResourceSystem:GetCoin(player)
    return self:GetItem(player, ItemTypeConst.Coin)
end

function ResourceSystem:ReduceCoin(player, amount)
    return self:ReduceItem(player, ItemTypeConst.Coin, amount)
end

-- 作弊器传入带符号的变化量，通用资源接口只接收正整数。
function ResourceSystem:CtChangeCoin(player, c2sData, s2cData)
    local request = pb.decode("C2SCtChangeCoin", c2sData.data or "")
    local amount = request.amount or 0
    local coin
    if amount < 0 then
        coin = self:ReduceCoin(player, -amount)
    else
        coin = self:AddItem(player, ItemTypeConst.Coin, amount)
    end

    if not coin then
        s2cData.code = amount < 0 and errorInfo.ErrorCode.CoinNotEnough or errorInfo.ErrorCode.ErrRequestParam
        return
    end

    -- 客户端按最终余额刷新，恰好扣完时也返回成功。
    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CCtChangeCoin", {coin = coin})
end

function ResourceSystem:GetLoginData(player)
    return {
        coin = self:GetCoin(player)
    }
end

skynet.server.resourceSystem = ResourceSystem
return ResourceSystem
