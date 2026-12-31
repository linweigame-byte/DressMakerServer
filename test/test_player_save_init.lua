-- 在服务端根目录执行 lua54 test/test_player_save_init.lua。读取实际配表，模拟 Redis 和 MySQL。
dofile("Server/Config/config.path")
package.path = lua_path
local function noop() end
local server = {}
local now = os.time({year = 2023, month = 12, day = 31, hour = 23, min = 59, sec = 59})
package.loaded.skynet = {server = server, getenv = function() return "100" end, GetTime = function() return now end}
package.loaded.pb = {}
package.loaded.protoc = {}
package.loaded.Log = {info = noop, debug = noop, error = noop}
local config = require "GameConfig"
local player = require "Player"
local accounts = require "AccountCenter"
local json = require "json"

-- Player 和 AccountCenter 加载时不注册业务系统，由游戏服统一加载。
local systems = {
    resourceSystem = "ResourceSystem",
    storageSystem = "StorageSystem",
    shopSystem = "ShopSystem",
    dressMakeSystem = "DressMakeSystem",
    npcSystem = "NPCSystem",
    dressCollectionSystem = "DressCollectionSystem",
}
for _, name in pairs(systems) do
    assert(not package.loaded["System." .. name], name)
end
for name in ("GameCmd RedisCache ServerManage skynet.socket PlayerCenter PlayerRecord Test Game2GameCMD ToAllGameCMD Gm Personal"):gmatch("%S+") do
    package.loaded[name] = {}
end
package.loaded.ClusterServer = require("Class").class()
assert(not package.loaded["System.CuttingSystem"])
require "GameServer"
assert(server.cuttingSystem and require("System.CuttingSystem") == server.cuttingSystem)
for key, name in pairs(systems) do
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
    for _, name in ipairs({"resourceSave", "storageSave", "shopSave"}) do
        assert(data[name].isEverInit, name)
    end
    assert(not next(data.npcSave.allMeasurements))
    local collection = data.dressCollectionSave
    assert(collection.lastDressId == 0 and not next(collection.allDresses) and not next(collection.finishedDesignIds))
    assert(data.resourceSave.coin == 400)
    local fabrics, accessories = data.storageSave.allFabrics, data.storageSave.allAccessories
    assert(count(fabrics) == 2 and fabrics.CottonDarkGrey and fabrics.LinenCoolGrey)
    for _, fabric in pairs(fabrics) do
        assert(count(fabric) == 2 and fabric.length == 3 and fabric.startOffset == 0)
    end
    assert(count(accessories) == 2 and accessories["Button Round A White"] == 5 and accessories["Button Round A Black"] == 5)
    local shop, dress = data.shopSave, data.dressMakeSave
    assert(dress.isEverInit == nil)
    assert(dress.currentDesign == nil and dress.designId == "" and dress.lastDesignId == 0)
    assert(dress.npcId == "" and dress.questId == "" and not next(dress.measurements))
    assert(not next(dress.patternSize) and not next(dress.mannequinShape))
    assert(not next(dress.panels) and not next(dress.sewnJoinQuality))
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
server.common = {Split = function(_, value) return {value} end}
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
assert(not inserted.storageSave.isEverInit and not inserted.shopSave.isEverInit)
assert(inserted.dressMakeSave.isEverInit == nil)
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
assert(other.storageSave.allFabrics.CottonDarkGrey ~= data.storageSave.allFabrics.CottonDarkGrey)

-- 冷读已消费的存档：不补金币和库存，不重复发商品，保留有效款式并补新款。
data.resourceSave.coin = 0
data.storageSave.allAccessories = {}
local roll = data.storageSave.allFabrics.CottonDarkGrey
roll.startOffset, roll.length = 0.5, 2.5
data.shopSave.allUnlockedFabrics = {Burlap = true, missing = true}
data.dressMakeSave.allUnlockedBodices = {DelilahBodice = true, missing = true}

-- 历史三围与当前委托分别保存，改动传入或取出的读数都不应覆盖历史。
local npc, album = server.npcSystem, server.dressCollectionSystem
local size = {chest = 85.5, waist = 65, hips = 90}
assert(not npc:GetMeasurements(first, "npc1"))
npc:SetMeasurements(first, "npc1", size)
size.chest = 90
local design = data.dressMakeSave
design.npcId, design.questId = "npc1", "quest1"
design.measurements = npc:GetMeasurements(first, design.npcId)
assert(design.measurements.chest == 85.5)
design.measurements.chest = 86
assert(npc:GetMeasurements(first, "npc1").chest == 85.5)

-- 入册只复制成衣外观，完工后清空委托和纸样，保留款式解锁及设计编号计数。
design.designId, design.lastDesignId = "7", 7
design.bodiceId, design.skirtLayer1Id = "DelilahBodice", "FrillSkirt"
design.mannequinShape = {chest = 0.5, waist = 0, hips = 1}
design.panels.p1 = {
    panelId = "p1", componentType = "Bodice", definitionId = design.bodiceId,
    fabricId = "CottonDarkGrey", cutX = 1.25, cutY = -0.2, cutAngle = 45,
    cutoutId = "9", hasBeenCut = true, placedOnMannequin = true
}
assert(not album:AddDress(first, "6", "旧请求"))
local dress, added = album:AddDress(first, "7", "  ")
assert(added and dress == album:GetDressByDesignId(first, "7"))
assert(dress.dressId == 1 and dress.name == "第 1 件作品" and dress.createdAt > 0)
assert(dress.bodiceId == design.bodiceId and dress.skirtLayer1Id == design.skirtLayer1Id)
assert(not dress.measurements and not dress.panels.p1.cutoutId and not dress.panels.p1.placedOnMannequin)
design.mannequinShape.chest = 0
design.panels.p1.cutX = 2
server.dressMakeSystem:EndCurrentDress(first)
assert(design.npcId == "" and design.questId == "" and not next(design.measurements))
assert(design.bodiceId == "" and design.skirtLayer1Id == "" and not next(design.panels))
assert(design.designId == "" and design.lastDesignId == 7 and design.allUnlockedBodices.DelilahBodice)
assert(dress.mannequinShape.chest == 0.5 and dress.panels.p1.cutX == 1.25)
assert(not album:SetDressName(second, 1, "其他玩家"))
assert(not album:SetDressName(first, 1, "  "))
local renamed, changed = album:SetDressName(first, 1, " 礼服 ")
assert(renamed == dress and changed and dress.name == "礼服")
local same, updated = album:SetDressName(first, 1, "礼服")
assert(same == dress and not updated)

-- 从周日年末跨到周一元旦，读档保留已消费的库存、历史三围和成衣。
now = now + 1
local instance = loadPlayer(info, data)
local saved = instance.gameData
assert(instance.basicInfo.lastLoginTime == now - 1)
assert(saved.shopSave.allUnlockedFabrics.missing)
instance:Init(request)
assert(instance.basicInfo.lastLoginTime == now and instance.basicInfo.lastGameTime == now)
assert(saved.resourceSave.coin == 0 and next(saved.storageSave.allAccessories) == nil)
assert(saved.npcSave.allMeasurements.npc1.chest == 85.5)
assert(saved.dressCollectionSave.allDresses["1"].name == "礼服")
local kept = saved.storageSave.allFabrics.CottonDarkGrey
assert(kept.startOffset == 0.5 and kept.length == 2.5)
assert(count(saved.shopSave.allUnlockedFabrics) == 1 and saved.shopSave.allUnlockedFabrics.Burlap)
checkUnlocks(saved.dressMakeSave.allUnlockedBodices, config.BodiceDefinition, 4)
checkNew(other)

-- 尚未赠送的账号合并已有物资，重复读档不重复发放。
local partial = loadPlayer(info, {
    resourceSave = {coin = 50},
    storageSave = {
        allFabrics = {CottonDarkGrey = {length = 1.5, startOffset = 0.25}},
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
assert(stock.allFabrics.CottonDarkGrey.startOffset == 0.25)
assert(count(stock.allAccessories) == 2 and stock.allAccessories["Button Round A White"] == 7)

-- 在线重连复用玩家数据，不重复发放物资。
server.playerCenter = {GetPlayer = function() return instance end}
local reconnect = {}
accounts:LoadUserFromMem(info.accountName, info.userID, reconnect)
instance:Init(request)
assert(reconnect.data.playerData.gameData == saved and saved.resourceSave.coin == 0)
assert(next(saved.storageSave.allAccessories) == nil and count(saved.shopSave.allUnlockedFabrics) == 1)
assert(saved.npcSave.allMeasurements.npc1.chest == 85.5)
local collection = saved.dressCollectionSave
assert(collection.lastDressId == 1 and collection.allDresses["1"].name == "礼服")
assert(collection.finishedDesignIds["7"] == 1)
-- 新设计开始后收到上一次完工请求，仍返回原成衣，保留新进度。
saved.dressMakeSave.designId, saved.dressMakeSave.lastDesignId = "8", 8
local previous, duplicateAdded = album:AddDress(instance, "7", "重复入册")
assert(duplicateAdded == false)
assert(previous == album:GetDress(instance, 1) and previous.name == "礼服")
assert(previous.panels.p1.cutAngle == 45 and saved.dressMakeSave.designId == "8")
assert(album:GetDressCount(instance) == 1 and album:GetNextDressId(instance) == 2)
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
