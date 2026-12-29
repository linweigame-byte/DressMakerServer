local skynet = require "skynet"
local oo = require "Class"
local ResourceSystem = oo.class()

function ResourceSystem:InitPlayer(player)
    local save = player.gameData.resourceSave
    if save.isEverInit then
        return
    end

    local config = skynet.server.gameConfig:GetPlayerAllCfg(player, "SValue")
    local coin = math.tointeger(config.initCoin)
    assert(coin and coin >= 0 and coin <= 2147483647 - save.coin, "初始金币配置无效")
    save.coin = save.coin + coin
    save.isEverInit = true
end

function ResourceSystem:GetCoin(player)
    return player.gameData.resourceSave.coin
end

-- 扣款成功返回剩余金币，失败返回 nil。
function ResourceSystem:ReduceCoin(player, amount)
    local save = player.gameData.resourceSave
    amount = math.tointeger(amount)
    if not amount or amount <= 0 or amount > save.coin then
        return nil
    end

    save.coin = save.coin - amount
    return save.coin
end

function ResourceSystem:GetLoginData(player)
    return {coin = self:GetCoin(player)}
end

skynet.server.resourceSystem = ResourceSystem
return ResourceSystem
