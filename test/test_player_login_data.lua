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
local dressSystem = require "System.DressMakeSystem"
local cuttingSystem = require "System.CuttingSystem"
local npcSystem = require "System.NPCSystem"
local collectionSystem = require "System.DressCollectionSystem"

local data = {
    resourceSave = {isEverInit = true, coin = 123},
    storageSave = {
        allFabrics = {CottonDarkGrey = {length = 2.5, startOffset = 0.5}},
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
        allUnlockedSleeves = {ChanterelleSleeve = true},
        designId = ""
    },
    cuttingSave = {lastCutoutId = 0, conformCutouts = {}}
}
require("DBData"):CheckNewFields(data, require("PlayerFields").InitGameData)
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
assert(roll.fabricId == "CottonDarkGrey" and roll.length == 2.5 and roll.startOffset == 0.5)
assert(item.key == "Button Round A White" and item.value == 3)
local shop, dress = first.shopLoginData, first.dressMakeLoginData
assert(dress.currentDesign == nil and #first.cuttingLoginData.cutouts == 0)
assert(#first.npcLoginData.measurements == 0)
local empty = first.dressCollectionLoginData
assert(empty.totalCount == 0 and empty.nextDressId == 1)
assert(empty.lastFinishedDesignId == "" and empty.lastFinishedDressId == 0)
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

-- 接取委托后尚未量体，回包只包含顾客、委托和初始选款。
local player = center:GetPlayer(7)
local design = data.dressMakeSave
design.npcId = "npc"
design.questId = "quest"
design.bodiceId = "DelilahBodice"
design.skirtLayer1Id = "FrillSkirt"
design.leftSleeveId = "ChanterelleSleeve"
local pending = center:GetLoginInfo(7).playerData.dressMakeLoginData.currentDesign
assert(pending.npcId == "npc" and pending.questId == "quest" and pending.designId == "")
assert(pending.bodiceId == design.bodiceId and pending.skirtLayer1Id == design.skirtLayer1Id)
assert(not pending.measurements and not pending.patternSize and not pending.mannequinShape)
assert(not pending.panels and not pending.sewnJoins)

-- 已确认的三围可独立于当前设计恢复。历史记录按顾客 ID 核对。
design.measurements = {chest = 85, waist = 65, hips = 90}
npcSystem:SetMeasurements(player, "npc", design.measurements)
npcSystem:SetMeasurements(player, "other", {chest = 88.5, waist = 69, hips = 93})
local measured = center:GetLoginInfo(7).playerData
local records = {}
for _, item in ipairs(measured.npcLoginData.measurements) do
    records[item.npcId] = item.measurements
end
assert(#measured.npcLoginData.measurements == 2 and records.npc.chest == 85 and records.other.chest == 88.5)
local selection = measured.dressMakeLoginData.currentDesign
assert(selection.measurements.waist == 65 and not selection.patternSize)
data.npcSave.allMeasurements.npc.chest = 86
assert(records.npc.chest == 85 and #first.npcLoginData.measurements == 0)

-- 同一设计包含已裁片、未裁纸样和零分接缝。断言按 ID 查找，避免依赖字典遍历顺序。
design.designId = "12"
design.patternSize = {chest = 86, waist = 66, hips = 91}
design.mannequinShape = {chest = 0, waist = 0, hips = 0}
design.panels = {
    p1 = {panelId = "p1", componentType = "Bodice", definitionId = "DelilahBodice"},
    p2 = {panelId = "p2", componentType = "Skirt", definitionId = "FrillSkirt", hasBeenCut = false}
}
design.sewnJoinQuality = {seam = 0, other = 88.5}
-- 复用批量裁剪业务逻辑，只在夹具中省去 protobuf 编解码。
local pb = require "pb"
pb.decode = function(_, data) return data end
pb.encode = function(_, data) return data end
local response = {}
cuttingSystem:CompleteCut(player, {data = {
    designId = "12", fabricId = "CottonDarkGrey",
    cuts = {{panelId = "p1", x = 1.25, y = -0.25, angle = 45, maxX = 1.55}}
}}, response)
local hole = response.data.results[1].cutout
dressSystem:SetPanelPlacement(design.panels.p1, true)
local snapshot = json:encode(data)
local current = center:GetLoginInfo(7).playerData
assert(json:encode(data) == snapshot)
local progress = current.dressMakeLoginData.currentDesign
assert(progress.designId == "12" and progress.npcId == "npc" and progress.questId == "quest")
assert(progress.measurements.chest == 85 and progress.patternSize.chest == 86 and progress.mannequinShape.chest == 0)
assert(progress.bodiceId == "DelilahBodice" and progress.skirtLayer1Id == "FrillSkirt")
assert(#progress.panels == 2 and #progress.sewnJoins == 2 and progress.sewnJoinQuality == nil)
local panels, scores = {}, {}
for _, panel in ipairs(progress.panels) do panels[panel.panelId] = panel end
for _, join in ipairs(progress.sewnJoins) do scores[join.joinId] = join.quality end
assert(panels.p1.hasBeenCut and panels.p1.placedOnMannequin and not panels.p2.hasBeenCut)
assert(scores.seam == 0 and scores.other == 88.5)
local cutout = current.cuttingLoginData.cutouts[1]
assert(cutout.id == panels.p1.cutoutId and cutout.panelId == "p1" and cutout.fabricId == "CottonDarkGrey")
assert(cutout.x == 1.25 and cutout.y == -0.25 and cutout.angle == 45)

-- 模拟完工后仍下发历史孔洞，整卷耗尽后清空。旧回包中的尺寸和裁片状态保持原值。
assert(collectionSystem:AddDress(player, "12", "礼服"))
design.panels.p1.placedOnMannequin = false
design.measurements.chest = 90
hole.patternSize.chest = 95
dressSystem:EndCurrentDress(player)
local history = center:GetLoginInfo(7).playerData
assert(history.dressMakeLoginData.currentDesign == nil and #history.cuttingLoginData.cutouts == 1)
assert(history.cuttingLoginData.cutouts[1].patternSize.chest == 95)
assert(#history.npcLoginData.measurements == 2 and selection.measurements.chest == 85)
local summary = history.dressCollectionLoginData
assert(summary.totalCount == 1 and summary.nextDressId == 2)
assert(summary.lastFinishedDesignId == "12" and summary.lastFinishedDressId == 1)
assert(not summary.allDresses and not summary.finishedDesignIds and not summary.panels)
assert(empty.totalCount == 0 and empty.lastFinishedDesignId == "")
assert(panels.p1.placedOnMannequin and progress.measurements.chest == 85 and cutout.patternSize.chest == 86)
cuttingSystem:RemoveFabricCutouts(player, "CottonDarkGrey")
assert(#center:GetLoginInfo(7).playerData.cuttingLoginData.cutouts == 0)
print("PASS player login data")
