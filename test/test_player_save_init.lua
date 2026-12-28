-- 在服务端根目录执行 lua54 test/test_player_save_init.lua。读取实际配表，模拟 Redis 和 MySQL。
dofile("Server/Config/config.path")
package.path = lua_path
local function noop() end
local server = {}
package.loaded.skynet = {server = server, getenv = function() return "100" end, GetTime = os.time}
package.loaded.pb = {}
package.loaded.protoc = {}
package.loaded.Log = {info = noop, debug = noop, error = noop}
local config = require "GameConfig"
local player = require "Player"
local accounts = require "AccountCenter"
local json = require "json"

-- Player 和 AccountCenter 加载时不注册业务系统，由游戏服统一加载。
local systems = {"ResourceSystem", "StorageSystem", "ShopSystem", "DressMakeSystem"}
for _, name in ipairs(systems) do
    assert(not package.loaded["System." .. name], name)
end
for name in ("GameCmd RedisCache ServerManage skynet.socket PlayerCenter PlayerRecord Test Game2GameCMD ToAllGameCMD Gm Personal"):gmatch("%S+") do
    package.loaded[name] = {}
end
package.loaded.ClusterServer = require("Class").class()
require "GameServer"
for _, name in ipairs(systems) do
    local key = name:sub(1, 1):lower() .. name:sub(2)
    local system = assert(server[key], name)
    assert(type(system.new) == "function" and type(system.InitPlayer) == "function")
    assert(require("System." .. name) == system)
end

for _, name in ipairs({"SValue", "Fabric", "Accessory", "BodiceDefinition", "CollarDefinition",
        "SkirtDefinition", "SleeveDefinition"}) do
    config:LoadOneJson("GameConfig", "Server/Config/GameConfig/" .. name .. "_data.json")
end

local function count(dictionary)
    local n = 0
    for id in pairs(dictionary) do
        assert(type(id) == "string")
        n = n + 1
    end
    return n
end

local function checkUnlocks(unlocked, definitions, expected)
    assert(count(unlocked) == expected)
    for id, value in pairs(unlocked) do
        assert(value == true and definitions[id], id)
    end
end

local function checkNew(data)
    for _, name in ipairs({"resourceSave", "storageSave", "shopSave", "dressMakeSave"}) do
        assert(data[name].isEverInit, name)
    end
    assert(data.resourceSave.coin == 400)
    local fabrics, accessories = data.storageSave.allFabrics, data.storageSave.allAccessories
    assert(count(fabrics) == 2 and fabrics.CottonDarkGrey.rollId ~= fabrics.LinenCoolGrey.rollId)
    for _, fabric in pairs(fabrics) do
        assert(fabric.id == nil and fabric.rollId and fabric.length == 3 and fabric.startOffset == 0)
    end
    assert(count(accessories) == 2 and accessories["Button Round A White"] == 5 and accessories["Button Round A Black"] == 5)
    local shop, dress = data.shopSave, data.dressMakeSave
    checkUnlocks(shop.allUnlockedFabrics, config.Fabric, 156)
    checkUnlocks(shop.allUnlockedAccessories, config.Accessory, 115)
    checkUnlocks(dress.allUnlockedBodices, config.BodiceDefinition, 4)
    checkUnlocks(dress.allUnlockedCollars, config.CollarDefinition, 1)
    checkUnlocks(dress.allUnlockedSkirts, config.SkirtDefinition, 7)
    checkUnlocks(dress.allUnlockedSleeves, config.SleeveDefinition, 8)
    assert(shop.allUnlockedFabrics.Burlap and dress.allUnlockedBodices.DelilahBodice)
end

local request = {addr = "local", data = {platform = "Local", loginAccount = "test", configType = "Main"}}
local inserted
local function written()
    return {affected_rows = 1}
end
config.DBInfoConfig = {playerTableCount = 1}
server.gameServer.curServerConfig = {IsCanReg = true}
server.redis = {incr = function() return 1 end, hset = noop, hget = noop, sismember = noop, exists = noop}
server.personal = {InitData = noop}
server.common = {
    Split = function(_, value) return {value} end,
    IsSameDay = function() return true end,
    IsNewWeek = noop, IsNewMonth = noop,
}
server.db = {Query = written, QueryPlayer = function(_, _, sql)
    local payload = assert(sql:match(" , '({[^']*})' %)$"))
    inserted = json:decode(payload)
    return written()
end}

-- 账号创建只写入默认结构，玩家进入游戏时才初始化各系统。
local response = {}
accounts:UserCreateToDB(request, response)
assert(response.code == 0)
assert(inserted.resourceSave.coin == 0 and not inserted.resourceSave.isEverInit)
assert(not inserted.storageSave.isEverInit and not inserted.shopSave.isEverInit and not inserted.dressMakeSave.isEverInit)
local record = response.data.playerData
local info, data = record.basicInfo, record.gameData
local first = player.new(info.userID, record)
first:Init(request)
checkNew(data)
checkNew(json:decode(json:encode(data)))

local function loadPlayer(basicInfo, gameData)
    server.db.QueryPlayer = function()
        return {{BasicInfo = json:encode(basicInfo), GameData = json:encode(gameData)}}
    end
    local loaded = {code = 0}
    accounts:LoadUserFromDB(request, loaded, 1, basicInfo.userID)
    return player.new(basicInfo.userID, loaded.data.playerData)
end

local second = loadPlayer({userID = 2, accountName = "second"}, {})
local other = second.gameData
assert(not other.resourceSave.isEverInit and other.resourceSave.coin == 0)
second:Init(request)
assert(other.storageSave.allFabrics.CottonDarkGrey.rollId ~= data.storageSave.allFabrics.CottonDarkGrey.rollId)

-- 冷读已消费的存档：不补金币和库存，不重复发商品，保留有效款式并补新款。
data.resourceSave.coin = 0
data.storageSave.allAccessories = {}
local roll = data.storageSave.allFabrics.CottonDarkGrey
roll.startOffset, roll.length = 0.5, 2.5
data.shopSave.allUnlockedFabrics = {Burlap = true, missing = true}
data.dressMakeSave.allUnlockedBodices = {DelilahBodice = true, missing = true}
local instance = loadPlayer(info, data)
local saved = instance.gameData
assert(saved.shopSave.allUnlockedFabrics.missing)
instance:Init(request)
assert(saved.resourceSave.coin == 0 and next(saved.storageSave.allAccessories) == nil)
local kept = saved.storageSave.allFabrics.CottonDarkGrey
assert(kept.rollId == roll.rollId and kept.startOffset == 0.5 and kept.length == 2.5)
assert(count(saved.shopSave.allUnlockedFabrics) == 1 and saved.shopSave.allUnlockedFabrics.Burlap)
checkUnlocks(saved.dressMakeSave.allUnlockedBodices, config.BodiceDefinition, 4)
checkNew(other)

-- 尚未赠送的账号合并已有物资，重复读档不重复发放。
local partial = loadPlayer(info, {
    resourceSave = {coin = 50},
    storageSave = {
        allFabrics = {CottonDarkGrey = {rollId = "old", length = 1.5, startOffset = 0.25}},
        allAccessories = {["Button Round A White"] = 2},
    },
})
partial:Init(request)
local reloaded = loadPlayer(info, partial.gameData)
reloaded:Init(request)
local again = reloaded.gameData
assert(again.resourceSave.coin == 450)
local stock = again.storageSave
assert(count(stock.allFabrics) == 2 and stock.allFabrics.CottonDarkGrey.length == 4.5)
assert(stock.allFabrics.CottonDarkGrey.rollId == "old" and stock.allFabrics.CottonDarkGrey.startOffset == 0.25)
assert(count(stock.allAccessories) == 2 and stock.allAccessories["Button Round A White"] == 7)

-- 在线重连复用玩家数据，不重复发放物资。
server.playerCenter = {GetPlayer = function() return instance end}
local reconnect = {}
accounts:LoadUserFromMem(info.accountName, info.userID, reconnect)
instance:Init(request)
assert(reconnect.data.playerData.gameData == saved and saved.resourceSave.coin == 0)
assert(next(saved.storageSave.allAccessories) == nil and count(saved.shopSave.allUnlockedFabrics) == 1)
instance:DeleteArchive()
checkNew(instance.gameData)
instance:Init(request)
checkNew(instance.gameData)

-- 配饰配置错误时不写入半份库存，修正后重试不会再次赠送金币。
local invalid = loadPlayer(info, {})
local amounts = config.SValue.initAccessoryAmounts
config.SValue.initAccessoryAmounts = {5}
assert(not pcall(invalid.InitNoData, invalid))
assert(not invalid.gameData.storageSave.isEverInit and next(invalid.gameData.storageSave.allFabrics) == nil)
config.SValue.initAccessoryAmounts = amounts
invalid:InitNoData()
checkNew(invalid.gameData)
print("PASS player save initialization")
