-- 在服务端根目录运行 lua54 test/test_player_login_data.lua。
dofile("Server/Config/config.path")
package.path = lua_path
local server = {personal = {GetDetail = function() end}}
package.loaded.skynet = {server = server, getenv = function() return "100" end, GetTime = os.time}
for name in ("Log GameCmd ClusterServer skynet.db.mysql pb"):gmatch("%S+") do
    package.loaded[name] = {}
end

local json = require "json"
local Player = require "Player"
local center = require "PlayerCenter"
require "System.ResourceSystem"
require "System.StorageSystem"
require "System.ShopSystem"
require "System.DressMakeSystem"

local data = {
    resourceSave = {isEverInit = true, coin = 123},
    storageSave = {
        allFabrics = {CottonDarkGrey = {rollId = "roll-1", length = 2.5, startOffset = 0.5}},
        allAccessories = {["Button Round A White"] = 3}
    },
    shopSave = {
        allUnlockedFabrics = {CottonDarkGrey = true, Burlap = true},
        allUnlockedAccessories = {["Button Round A White"] = true}
    },
    dressMakeSave = {
        allUnlockedBodices = {DelilahBodice = true},
        allUnlockedCollars = {NoCollar = true},
        allUnlockedSkirts = {FrillSkirt = true},
        allUnlockedSleeves = {ChanterelleSleeve = true}
    }
}
local info = {userID = 7, accountName = "test", isNewPlayer = true, accountStatus = 1}
center:Init()
center.playerList[7] = {player = Player.new(7, {basicInfo = info, gameData = data})}
assert(center:GetLoginInfo(8) == nil)

local before = json:encode(data)
local login = center:GetLoginInfo(7)
assert(login.userId == 7 and login.account == "test" and login.serverTime)
local first = login.playerData
assert(first.isNewPlayer and first.accountStatus == 1 and not info.isNewPlayer)
assert(first.resourceLoginData.coin == 123 and first.resourceLoginData.isEverInit == nil)
local storage = first.storageLoginData
local roll, item = storage.fabrics[1], storage.accessories[1]
assert(roll.fabricId == "CottonDarkGrey" and roll.rollId == "roll-1" and roll.length == 2.5 and roll.startOffset == 0.5)
assert(item.key == "Button Round A White" and item.value == 3)
local shop, dress = first.shopLoginData, first.dressMakeLoginData
assert(#shop.unlockedFabricIds == 2 and shop.unlockedFabricIds[1] ~= shop.unlockedFabricIds[2])
for _, id in ipairs(shop.unlockedFabricIds) do assert(data.shopSave.allUnlockedFabrics[id]) end
assert(shop.unlockedAccessoryIds[1] == "Button Round A White")
assert(dress.unlockedBodiceIds[1] == "DelilahBodice" and dress.unlockedCollarIds[1] == "NoCollar")
assert(dress.unlockedSkirtIds[1] == "FrillSkirt" and dress.unlockedSleeveIds[1] == "ChanterelleSleeve")
assert(json:encode(data) == before)

-- 重登读取最新存档，之前的回包不持有存档引用。
data.resourceSave.coin = 0
data.storageSave.allFabrics.CottonDarkGrey.length = 1
data.storageSave.allAccessories = {}
data.shopSave.allUnlockedFabrics.Burlap = nil
data.dressMakeSave.allUnlockedCollars = {}
local second = center:GetLoginInfo(7).playerData
assert(not second.isNewPlayer and second.resourceLoginData.coin == 0)
assert(second.storageLoginData.fabrics[1].length == 1 and #second.storageLoginData.accessories == 0)
assert(#second.shopLoginData.unlockedFabricIds == 1 and #second.dressMakeLoginData.unlockedCollarIds == 0)
assert(roll.length == 2.5 and #shop.unlockedFabricIds == 2 and dress.unlockedCollarIds[1] == "NoCollar")
print("PASS player login data")
