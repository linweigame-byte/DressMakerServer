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

function ResourceSystem:GetLoginData(player)
    return {coin = player.gameData.resourceSave.coin}
end

skynet.server.resourceSystem = ResourceSystem
return ResourceSystem
