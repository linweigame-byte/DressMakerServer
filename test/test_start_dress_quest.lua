-- 在服务端根目录执行 lua54 test/test_start_dress_quest.lua。用真实配置和 GameCMD 路由测试接单。
dofile("Server/Config/config.path")
package.path = lua_path
local server = {redis = {get = function() end, smembers = function() return {} end}}
package.loaded.skynet = {server = server, getenv = function() return "100" end, GetTime = os.time}
for name in ("Log GameCmd RedisCache ServerManage skynet.socket PlayerCenter PlayerRecord Test Game2GameCMD ToAllGameCMD Gm Personal protoc"):gmatch("%S+") do
    package.loaded[name] = {}
end
package.loaded.ClusterServer = require("Class").class()
package.loaded.pb = {
    enum = function(_, name) return name == "StartDressQuest" and 103005 or name end,
    decode = function(name, data)
        assert(name == "C2SStartDressQuest")
        return data
    end,
    encode = function(name, data)
        assert(name == "S2CStartDressQuest")
        return data
    end
}

local json = require "json"
local errors = require("ErrorInfo").ErrorCode
local config = require "GameConfig"
local game = require "GameServer"
game.serverInfo = {}
game:Init()
local route = assert(game.GameCMD[103005])
local dress = server.dressMakeSystem
assert(route[1] == dress and route[2] == dress.StartDressQuest)
for _, name in ipairs({"NPC", "Quest", "BodiceDefinition", "CollarDefinition", "SkirtDefinition", "SleeveDefinition"}) do
    config:LoadOneJson("GameConfig", "Server/Config/GameConfig/" .. name .. "_data.json")
end

local player = {basicInfo = {configType = "Main"}, gameData = {}}
require("DBData"):Traversal(player.gameData, require("PlayerFields").InitGameData)
dress:InitPlayer(player)
local save = player.gameData.dressMakeSave
local function start(npcId, selection, expected)
    local before = json:encode(player.gameData)
    local response = {}
    route[2](route[1], player, {data = {npcId = npcId, selection = selection}}, response)
    assert(response.code == expected, tostring(response.code))
    if expected ~= 0 then
        assert(not response.data and json:encode(player.gameData) == before)
        return
    end
    local current = response.data.currentDress
    assert(json:encode(current) == json:encode(dress:GetLoginData(player).currentDesign))
    assert(current.designId == "" and not current.panels and not current.mannequinShape)
    assert(not dress:GetCurrentDesign(player) and not next(save.panels))
    return current
end

local selection = {
    bodiceId = "DelilahBodice", collarId = "NoCollar", skirtLayer1Id = "FrillSkirt",
    leftSleeveId = "ChanterelleSleeve", rightSleeveId = "NoRightSleeve"
}
local first = start("Cha3Test", selection, 0)
assert(first.npcId == "Cha3Test" and first.questId == "Cha3Fitting" and not first.measurements)
for key, id in pairs(selection) do assert(first[key] == id) end

-- 失败请求必须保留原委托。仅有委托记录、缺少顾客配置的 ID 也不能接单。
start("", selection, errors.ErrRequestParam)
config.NPC.Rose = nil
start("Rose", selection, errors.NoExistCfg)
config.NPC.noQuest = {id = "noQuest"}
start("noQuest", selection, errors.NoExistCfg)
start("Cha3Test", nil, errors.ErrRequestParam)
start("Cha3Test", {bodiceId = "DelilahBodice"}, errors.ErrRequestParam)
start("Cha3Test", {skirtLayer1Id = "FrillSkirt"}, errors.ErrRequestParam)
local invalid = table.deeoCopy(selection)
invalid.skirtLayer2Id = "FrillSkirt"
start("Cha3Test", invalid, errors.ErrRequestParam)
invalid.skirtLayer2Id = "RuffleSkirt"
invalid.rightSleeveId = "ChanterelleSleeve"
start("Cha3Test", invalid, errors.ErrRequestParam)
invalid.rightSleeveId = "missing"
start("Cha3Test", invalid, errors.NoExistCfg)
save.allUnlockedCollars.NoCollar = nil
start("Cha3Test", selection, errors.StyleLocked)
save.allUnlockedCollars.NoCollar = true

-- 测试中补一位有多个委托的顾客，核对随机结果归属及量体记录隔离。
config.NPC.Rose = {id = "Rose"}
server.npcSystem:SetMeasurements(player, "Rose", {chest = 85.5, waist = 65, hips = 90})
local rose = start("Rose", {bodiceId = "DelilahBodice", skirtLayer2Id = "RuffleSkirt"}, 0)
assert(config.Quest[rose.questId].npcId == "Rose" and rose.measurements.chest == 85.5)
assert(rose.skirtLayer1Id == "" and rose.skirtLayer2Id == "RuffleSkirt" and rose.leftSleeveId == "")
start("Cha3Test", invalid, errors.NoExistCfg)
rose.measurements.chest = 100
assert(save.measurements.chest == 85.5)
save.measurements.waist = 70
assert(server.npcSystem:GetMeasurements(player, "Rose").waist == 65)
assert(not start("Cha3Test", selection, 0).measurements and save.lastDesignId == 0)

-- 确认后禁止直接换单，重新设计后可接新委托，设计编号和历史孔洞保留。
local request = table.deeoCopy(selection)
request.npcId, request.questId = save.npcId, save.questId
request.measurements = {chest = 85, waist = 65, hips = 90}
request.patternSize = request.measurements
request.mannequinShape = {chest = 0, waist = 0, hips = 0}
assert(dress:CreateDesign(player, request))
start("Rose", selection, errors.DesignAlreadyExist)
assert(dress:ResetDesign(player, "1"))
player.gameData.cuttingSave.conformCutouts.cotton = {old = {id = "old"}}
local resumed = start("Rose", selection, 0)
assert(resumed.measurements.waist == 65 and save.lastDesignId == 1)
assert(player.gameData.cuttingSave.conformCutouts.cotton.old)
print("PASS StartDressQuest route, selection, quest switching, history and design lock")
