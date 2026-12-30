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
    enum = function(_, name)
        if name == "StartDressQuest" then return 103005 end
        if name == "ConfirmNPCMeasurements" then return 105001 end
        return name
    end,
    decode = function(name, data)
        assert(name == "C2SStartDressQuest" or name == "C2SConfirmNPCMeasurements")
        return data
    end,
    encode = function(name, data)
        assert(name == "S2CStartDressQuest" or name == "S2CConfirmNPCMeasurements")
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

local measureRoute = assert(game.GameCMD[105001])
assert(measureRoute[1] == server.npcSystem and measureRoute[2] == server.npcSystem.ConfirmNPCMeasurements)
local function measure(npcId, measurements, code)
    local before = json:encode(player.gameData)
    local response = {}
    measureRoute[2](measureRoute[1], player, {data = {npcId = npcId, measurements = measurements}}, response)
    assert(response.code == code, tostring(response.code))
    if code ~= 0 then
        assert(not response.data and before == json:encode(player.gameData))
        return
    end
    assert(response.data.npcId == npcId and response.data.measurements.chest == measurements.chest)
    assert(json:encode(save.measurements) == json:encode(measurements))
    assert(json:encode(server.npcSystem:GetMeasurements(player, npcId)) == json:encode(measurements))
end
local size = {chest = 85.25, waist = 65.5, hips = 90.75}
measure("Cha3Test", size, errors.QuestMismatch)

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

-- 确认设计必须使用已保存的三围，验证失败时不影响顾客历史。
local request = table.deeoCopy(selection)
request.patternSize = {chest = 86, waist = 66, hips = 91}
request.mannequinShape = {chest = 0, waist = 0, hips = 0}
local _, err = dress:CreateDesign(player, request)
assert(err == errors.NPCNotMeasured)
measure("Rose", size, errors.QuestMismatch)
measure("Cha3Test", nil, errors.ErrRequestParam)
for _, value in ipairs({0, -1, math.huge, 0/0}) do
    measure("Cha3Test", {chest = 85, waist = value, hips = 90}, errors.ErrRequestParam)
end
measure("Cha3Test", size, 0)
assert(save.measurements ~= player.gameData.npcSave.allMeasurements.Cha3Test)
size.chest = 86.75
assert(save.measurements.chest == 85.25)
measure("Cha3Test", size, 0)
local login = dress:GetLoginData(player).currentDesign
assert(login.measurements.chest == 86.75 and login.designId == "")
-- 即使旧请求仍带有顾客和读数，也不能覆盖当前委托。
request.npcId, request.questId, request.measurements = "Rose", "RoseWork", {chest = 1, waist = 1, hips = 1}
local confirmed = assert(dress:CreateDesign(player, request))
assert(confirmed.npcId == "Cha3Test" and confirmed.questId == "Cha3Fitting")
assert(confirmed.measurements.chest == 86.75 and confirmed.patternSize.chest == 86)
measure("Cha3Test", size, errors.DesignAlreadyExist)
start("Rose", selection, errors.DesignAlreadyExist)
assert(dress:ResetDesign(player, "1"))
assert(save.measurements.chest == 86.75)
player.gameData.cuttingSave.conformCutouts.cotton = {old = {id = "old"}}
local resumed = start("Rose", selection, 0)
assert(resumed.measurements.waist == 65 and save.lastDesignId == 1)
assert(player.gameData.cuttingSave.conformCutouts.cotton.old)
local again = start("Cha3Test", selection, 0)
assert(again.measurements.chest == 86.75)
print("PASS quest, measurements, history, design lock and redesign")
