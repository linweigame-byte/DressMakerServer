-- 服务端根目录执行 lua54 test/test_dress_collection.lua，走正式 GameCMD 路由。
dofile("Server/Config/config.path")
package.path = lua_path
local server = {redis = {get = function() end, smembers = function() return {} end}}
local now = 2200000000
package.loaded.skynet = {server = server, getenv = function() return "100" end, GetTime = function() return now end}
for name in ("Log GameCmd RedisCache ServerManage skynet.socket PlayerCenter PlayerRecord Test Game2GameCMD ToAllGameCMD Gm Personal protoc"):gmatch("%S+") do
    package.loaded[name] = {}
end
package.loaded.ClusterServer = require("Class").class()
local commands = {GetDressCollection = 106001, GetDressDetail = 106002, RenameDress = 106003, CtGenerateRandomDress = 999002}
local command
package.loaded.pb = {
    enum = function(_, name) return commands[name] or name end,
    decode = function(name, data) assert(name == "C2S" .. command) return data end,
    encode = function(name, data) assert(name == "S2C" .. command) return data end
}

local json = require "json"
local errors = require("ErrorInfo").ErrorCode
local game = require "GameServer"
game.serverInfo = {}
game:Init()
local album = server.dressCollectionSystem
local function send(player, name, request, expected)
    command = name
    local routes = name == "CtGenerateRandomDress" and game.CheatCMD or game.GameCMD
    local route = assert(routes[commands[name]])
    assert(route[1] == album and route[2] == album[name])
    local response = {}
    route[2](route[1], player, {data = request}, response)
    assert(response.code == (expected or 0), name .. " code=" .. tostring(response.code))
    if expected then assert(not response.data) end
    return response.data
end

local function createPlayer(id)
    local data = {}
    require("DBData"):Traversal(data, require("PlayerFields").InitGameData)
    local player = require("Player").new(id, {basicInfo = {userID = id}, gameData = data})
    album:InitPlayer(player)
    return player
end

local player, other = createPlayer(1), createPlayer(2)
local function page(offset, newestFirst, limit, expected)
    return send(player, "GetDressCollection", {offset = offset, limit = limit, newestFirst = newestFirst}, expected)
end
local empty = page(0, true, 20)
assert(empty.totalCount == 0 and #empty.dresses == 0)
page(-1, false, 20, errors.ErrRequestParam)
page(0, false, 0, errors.ErrRequestParam)
page(0, true, 21, errors.ErrRequestParam)

-- 使用入册接口生成无库存依赖的作品，故意让最晚入册的作品编号较小。
local function add(owner, i, timestamp)
    now = timestamp
    local design = owner.gameData.dressMakeSave
    design.designId = tostring(i + 100)
    design.bodiceId, design.skirtLayer2Id = "bodice", "skirt"
    design.mannequinShape = {chest = 0, waist = 0.5, hips = 1}
    design.panels = {
        b = {componentType = "Skirt", definitionId = "skirt", fabricId = "linen", cutX = i, cutY = 0, cutAngle = 15},
        a = {componentType = "Bodice", definitionId = "bodice", fabricId = "silk", cutX = 3.25, cutY = -0.125, cutAngle = -45}
    }
    local dress = assert(album:AddDress(owner, design.designId, "作品" .. i))
    assert(dress.dressId == i)
    server.dressMakeSystem:EndCurrentDress(owner)
end
for i = 1, 22 do add(player, i, i == 1 and 2200000001 or 2200000000) end
local before = json:encode(player.gameData)
local first, last = page(0, true, 20), page(20, true, 20)
assert(first.totalCount == 22 and first.offset == 0 and #first.dresses == 20)
assert(last.totalCount == 22 and last.offset == 20 and #last.dresses == 2)
assert(first.dresses[1].dressId == 1 and first.dresses[1].createdAt == 2200000001)
assert(not first.dresses[1].panels and not first.dresses[1].selection and not first.dresses[1].designId)
for i = 2, 20 do assert(first.dresses[i].dressId == 24 - i) end
assert(last.dresses[1].dressId == 3 and last.dresses[2].dressId == 2)
assert(#page(22, true, 20).dresses == 0 and #page(50, false, 20).dresses == 0)
local oldest = page(0, false, 2)
assert(oldest.dresses[1].dressId == 2 and oldest.dresses[2].dressId == 3)
assert(page(21, false, 2).dresses[1].dressId == 1)

local detail = send(player, "GetDressDetail", {dressId = 1}).dress
assert(detail.summary.name == "作品1" and detail.selection.skirtLayer2Id == "skirt")
assert(#detail.panels == 2 and detail.panels[1].panelId == "a" and detail.panels[2].panelId == "b")
assert(detail.panels[1].cutX == 3.25 and detail.panels[1].cutY == -0.125 and detail.panels[1].cutAngle == -45)
assert(detail.mannequinShape.chest == 0 and detail.mannequinShape.waist == 0.5)
detail.mannequinShape.chest = 1
detail.panels[1].fabricId = "changed"
send(other, "GetDressDetail", {dressId = 1}, errors.DressNotExist)
send(other, "RenameDress", {dressId = 1, name = "越权"}, errors.DressNotExist)
send(player, "RenameDress", {dressId = 1, name = "  "}, errors.DressNameEmpty)
assert(json:encode(player.gameData) == before)

-- 改名后列表和详情同步更新，之前的回包及其他账号的同编号作品保持原值。
add(other, 1, now)
local rename = {dressId = 1, name = "  雾蓝·礼服  "}
local result = send(player, "RenameDress", rename)
assert(result.dressId == 1 and result.name == "雾蓝·礼服")
assert(send(player, "RenameDress", rename).name == result.name)
assert(page(0, true, 1).dresses[1].name == result.name)
assert(send(player, "GetDressDetail", {dressId = 1}).dress.summary.name == result.name)
assert(first.dresses[1].name == "作品1" and album:GetDress(other, 1).name == "作品1")

add(player, 23, 2200000002)
local updated = page(0, true, 2)
assert(updated.totalCount == 23 and updated.dresses[1].dressId == 23 and updated.dresses[2].dressId == 1)
player.gameData = json:decode(json:encode(player.gameData))
album:InitPlayer(player)
assert(page(0, true, 2).dresses[2].name == result.name)
print("PASS dress collection paging, detail, rename and player isolation")

-- 真实款式和布料配置。保留进行中的委托、库存和永久孔洞，检查随机生成的隔离性。
local config = require "GameConfig"
for _, name in ipairs({"BodiceDefinition", "CollarDefinition", "SkirtDefinition", "SleeveDefinition", "Fabric"}) do
    config:LoadOneJson("GameConfig", "Server/Config/GameConfig/" .. name .. "_data.json")
end
server.dressMakeSystem:InitPlayer(player)
local data = player.gameData
local design = data.dressMakeSave
design.designId, design.questId = "124", "quest"
data.storageSave.allFabrics.Burlap = {length = 2, startOffset = 1}
data.cuttingSave.conformCutouts.Burlap = {["1"] = {id = "1"}}
local snapshot = json:encode(data)
local order = player.tmpData.dressOrder

local function checkRandomDress(dress)
    assert(dress.dressId == 24 and dress.name == "随机作品 024" and dress.createdAt == now)
    assert(not dress.designId and dress.mannequinShape ~= design.mannequinShape)
    for _, key in ipairs({"chest", "waist", "hips"}) do
        local value = dress.mannequinShape[key]
        assert(value >= 0 and value <= 1)
    end

    local expected = {}
    local function checkPart(kind, id, unlocked)
        assert(unlocked[id])
        local style = config[kind .. "Definition"][id]
        local fabricId
        for _, panelId in ipairs(style.zones) do
            local panel = assert(dress.panels[panelId])
            assert(panel.panelId == panelId and panel.definitionId == id and panel.componentType == kind)
            fabricId = fabricId or panel.fabricId
            assert(panel.fabricId == fabricId and config.Fabric[fabricId].material ~= "")
            assert(panel.cutX >= 0.5 and panel.cutX <= 9.5 and panel.cutY >= -0.25 and panel.cutY <= 0.25)
            assert(panel.cutAngle >= -180 and panel.cutAngle <= 180 and not panel.cutoutId)
            expected[panelId] = true
        end
        return style
    end
    checkPart("Bodice", dress.bodiceId, design.allUnlockedBodices)
    checkPart("Collar", dress.collarId, design.allUnlockedCollars)
    assert(checkPart("Sleeve", dress.leftSleeveId, design.allUnlockedSleeves).isLeft)
    assert(not checkPart("Sleeve", dress.rightSleeveId, design.allUnlockedSleeves).isLeft)
    assert(dress.skirtLayer1Id ~= "")
    for layer = 1, 3 do
        local id = dress["skirtLayer" .. layer .. "Id"]
        if id ~= "" then
            assert(checkPart("Skirt", id, design.allUnlockedSkirts).layer == layer)
        end
    end
    for panelId in pairs(dress.panels) do assert(expected[panelId]) end
end

for i = 1, 30 do
    checkRandomDress(assert(album:GenerateRandomDressForCheat(player)))
end
assert(json:encode(data) == snapshot and player.tmpData.dressOrder == order)

-- 只解锁第三层时仍可生成，无袖选项保留 ID，空材质布料不参与取样。
design.allUnlockedSkirts = {TestSuitSet02_Skirt = true}
design.allUnlockedSleeves = {NoSleeves = true, NoRightSleeve = true}
design.allUnlockedCollars = {}
local fabrics = config.Fabric
config.Fabric = {Burlap = config.Fabric.Burlap, empty = {id = "empty", material = ""}}
local sample = assert(album:GenerateRandomDressForCheat(player))
assert(sample.skirtLayer1Id == "" and sample.skirtLayer2Id == "" and sample.skirtLayer3Id == "TestSuitSet02_Skirt")
assert(sample.collarId == "" and sample.leftSleeveId == "NoSleeves" and sample.rightSleeveId == "NoRightSleeve")
for _, panel in pairs(sample.panels) do
    assert(panel.fabricId == "Burlap" and (panel.componentType == "Bodice" or panel.componentType == "Skirt"))
end
config.Fabric.Burlap = nil
local beforeFailure = json:encode(data)
send(player, "CtGenerateRandomDress", {}, errors.NoExistCfg)
assert(json:encode(data) == beforeFailure and album:GetNextDressId(player) == 24)
config.Fabric = fabrics
print("PASS random dress style selection, panel sampling and save isolation")

-- 正式作品 23 之后连续生成两件随机作品。制作进度、库存和正式完工索引都应保留。
local function productionState()
    return json:encode({data.dressMakeSave, data.storageSave, data.cuttingSave, data.dressCollectionSave.finishedDesignIds})
end
local beforeRandom = productionState()
for id = 24, 25 do
    local response = send(player, "CtGenerateRandomDress", {})
    assert(response.totalCount == id and response.nextDressId == id + 1)
    assert(response.dress.dressId == id and response.dress.name == string.format("随机作品 %03d", id))
    assert(response.dress.createdAt == now and not response.dress.panels and not response.dress.mannequinShape)
    assert(not album:GetDress(player, id).designId and productionState() == beforeRandom)
    assert(page(0, true, 1).dresses[1].dressId == id)
end
local retry, added = album:AddDress(player, "123", "重试")
assert(not added and retry.dressId == 23 and album:GetDressCount(player) == 25)
assert(design.designId == "124" and design.questId == "quest")
send(player, "RenameDress", {dressId = 24, name = "随机礼服"})
send(other, "GetDressDetail", {dressId = 24}, errors.DressNotExist)

-- 重新读档后，图册总数包含随机作品，正式完工仍可按设计编号找回原作品。
player.gameData = json:decode(json:encode(data))
album:InitPlayer(player)
local login = album:GetLoginData(player)
assert(login.totalCount == 25 and login.nextDressId == 26)
assert(album:GetDressByDesignId(player, "123").dressId == 23)
local restored = send(player, "GetDressDetail", {dressId = 24}).dress
assert(restored.summary.name == "随机礼服" and #restored.panels > 0)
assert(restored.selection.skirtLayer3Id == "TestSuitSet02_Skirt")
assert(page(0, true, 2).dresses[2].name == restored.summary.name)
add(player, 26, now + 1)
login = album:GetLoginData(player)
assert(login.totalCount == 26 and login.nextDressId == 27)
assert(album:GetDressByDesignId(player, "126").dressId == 26)
print("PASS random dress insertion, paging, rename, reload and formal finish retries")
