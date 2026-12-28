local skynet = require "skynet"
local oo = require "Class"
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

skynet.server.shopSystem = ShopSystem
return ShopSystem
