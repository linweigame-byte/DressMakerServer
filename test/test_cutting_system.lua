-- 在服务端根目录执行 lua54 test/test_cutting_system.lua，使用实际款式配置和存档结构。
dofile("Server/Config/config.path")
package.path = lua_path
package.loaded.skynet = {server = {}}
-- 业务测试直接传递消息表，同时检查制衣和裁剪的请求及返回类型。
package.loaded.pb = {
    decode = function(name, data)
        assert(name == "C2SConfirmDressDesign" or name == "C2SCloseDressDesign"
            or name == "C2SSetPanelPlaced" or name == "C2SCompleteSewing" or name == "C2SCompleteCut" or name == "C2SUndoCut"
            or name == "C2SDiscardFabricFront" or name == "C2SPurchaseFabric")
        return data
    end,
    encode = function(name, data)
        assert(name == "S2CConfirmDressDesign" or name == "S2CCloseDressDesign"
            or name == "S2CSetPanelPlaced" or name == "S2CCompleteSewing" or name == "S2CCompleteCut" or name == "S2CUndoCut"
            or name == "S2CDiscardFabricFront" or name == "S2CPurchaseFabric")
        return data
    end,
}
package.loaded.protoc = {}
package.loaded.Log = {}
local config = require "GameConfig"
local json = require "json"
local errors = require("ErrorInfo").ErrorCode
local db = require "DBData"
local fields = require "PlayerFields"
local dress = require "System.DressMakeSystem"
local storage = require "System.StorageSystem"
local cutting = require "System.CuttingSystem"
local shop = require "System.ShopSystem"
local resources = require "System.ResourceSystem"
for _, name in ipairs({"SValue", "Fabric", "Accessory", "BodiceDefinition", "SkirtDefinition", "CollarDefinition", "SleeveDefinition"}) do
    config:LoadOneJson("GameConfig", "Server/Config/GameConfig/" .. name .. "_data.json")
end

local function newPlayer()
    local player = {basicInfo = {configType = "Main"}, gameData = {}}
    db:Traversal(player.gameData, fields.InitGameData)
    dress:InitPlayer(player)
    storage:InitPlayer(player)
    return player
end

local player, other = newPlayer(), newPlayer()
local data = {
    patternSize = {chest = 86, waist = 66, hips = 91},
    mannequinShape = {chest = 0, waist = 0.25, hips = 0.5},
    bodiceId = "DelilahBodice", collarId = "NoCollar", skirtLayer1Id = "FrillSkirt",
    leftSleeveId = "ChanterelleSleeve", rightSleeveId = "NoRightSleeve",
}

local function confirm(request, code)
    local save = player.gameData.dressMakeSave
    local previous = json:encode(save)
    local response = {}
    dress:ConfirmDressDesign(player, {data = request}, response)
    assert(response.code == code, tostring(response.code))
    if code ~= 0 then
        assert(not response.data and previous == json:encode(save))
    end
    return response.data
end

-- 顾客、委托与量体结果仅从制衣存档读取。
local function prepareQuest()
    local save = player.gameData.dressMakeSave
    save.npcId, save.questId = "npc", "quest"
    assert(not dress:SetQuestMeasurements(player, "npc", {chest = 85, waist = 65, hips = 90}))
end
confirm(data, errors.QuestMismatch)
prepareQuest()

-- 拒绝错误参数和未解锁的款式，不能留下半份设计或消耗设计编号。
for _, field in ipairs({"bodiceId", "skirtLayer1Id", "patternSize", "mannequinShape"}) do
    local request = table.deeoCopy(data)
    request[field] = nil
    confirm(request, errors.ErrRequestParam)
end
local invalid = table.deeoCopy(data)
invalid.patternSize.chest = 0
confirm(invalid, errors.ErrRequestParam)
invalid.patternSize.chest = 86
invalid.mannequinShape.hips = 1.1
confirm(invalid, errors.ErrRequestParam)
data.skirtLayer2Id = "FrillSkirt"
confirm(data, errors.ErrRequestParam)
data.skirtLayer2Id = "RuffleSkirt"
data.rightSleeveId = "ChanterelleSleeve"
confirm(data, errors.ErrRequestParam)
data.rightSleeveId = "missing"
confirm(data, errors.NoExistCfg)
data.rightSleeveId = "NoRightSleeve"
player.gameData.dressMakeSave.allUnlockedBodices.DelilahBodice = nil
confirm(data, errors.StyleLocked)
dress:InitPlayer(player)

-- 全零人台变形有效，确认回包和重登应恢复同一设计。
data.mannequinShape = {chest = 0, waist = 0, hips = 0}
local result = confirm(data, 0).design
local design = assert(dress:GetCurrentDesign(player))
assert(design == player.gameData.dressMakeSave and design.currentDesign == nil)
assert(result.designId == "1" and result.designId == design.designId)
assert(result.measurements.chest == 85 and result.patternSize.chest == 86 and result.mannequinShape.hips == 0)
assert(#result.panels == 67 and #result.sewnJoins == 0)
assert(json:encode(result) == json:encode(dress:GetLoginData(player).currentDesign))
confirm(data, errors.DesignAlreadyExist)
local count = 0
for id, panel in pairs(design.panels) do
    assert(id == panel.panelId)
    count = count + 1
end
assert(count == 8 + 8 + 48 + 3)
local fabricId = "CottonDarkGrey"
local roll = storage:GetFabric(player, fabricId)
roll.length, roll.startOffset = 2.5, 0.5
local cut = {designId = design.designId, panelId = "DelilahBodice_V0_P0",
    fabricId = fabricId, x = 1.25, y = 0.3, angle = 45, maxX = 1.55}
local panel = dress:GetPanel(design, cut.panelId)
local function place(request, expected)
    local before = json:encode(player.gameData)
    local response = {}
    dress:SetPanelPlaced(player, {data = request}, response)
    assert(response.code == expected)
    if expected ~= 0 then
        assert(not response.data and before == json:encode(player.gameData))
        return
    end
    local result = response.data
    assert(result.designId == request.designId and result.panel.panelId == request.panelId)
    assert(result.panel.cutoutId == request.cutoutId and result.panel.placedOnMannequin == request.placedOnMannequin)
end
local placement = {designId = design.designId, panelId = cut.panelId, cutoutId = "old", placedOnMannequin = true}
place(placement, errors.PanelNotCut)
-- 测试通过正式批量裁剪入口生成单片数据，查询只访问本用例的玩家存档。
local function addCutout(target, piece)
    local response = {}
    cutting:CompleteCut(target, {data = {
        designId = piece.designId, fabricId = piece.fabricId, cuts = {piece}
    }}, response)
    return response.data and response.data.results[1].cutout
end

local function getCutout(target, fabric, id)
    local holes = target.gameData.cuttingSave.conformCutouts[fabric]
    return holes and holes[id]
end

local first = assert(addCutout(player, cut))
assert(first.componentType == "Bodice" and first.panelId == cut.panelId)
assert(panel.hasBeenCut and panel.cutX == cut.x and panel.cutoutId == first.id)
assert(first.patternSize ~= design.patternSize and first.mannequinShape ~= design.mannequinShape)
assert(not addCutout(player, cut) and not getCutout(other, fabricId, first.id))
place({designId = "old"}, errors.DesignMismatch)
place({designId = design.designId, panelId = "missing"}, errors.PanelNotExist)
place(placement, errors.CutoutMismatch)
placement.cutoutId = first.id
place(placement, 0)
place(placement, 0)
for _, item in ipairs(dress:GetLoginData(player).currentDesign.panels) do
    if item.panelId == panel.panelId then assert(item.placedOnMannequin) end
end
local sewing = {designId = design.designId, joinId = "a", quality = 0, requiredPanels = {}}
local function sew(expected, score)
    local before = json:encode(player.gameData)
    local response = {}
    dress:CompleteSewing(player, {data = sewing}, response)
    assert(response.code == expected, tostring(response.code))
    if expected ~= 0 then
        assert(not response.data and before == json:encode(player.gameData))
        return
    end
    assert(response.data.designId == sewing.designId and response.data.sewnJoin.joinId == sewing.joinId)
    assert(response.data.sewnJoin.quality == score and design.sewnJoinQuality[sewing.joinId] == score)
end
sew(errors.ErrRequestParam)
sewing.designId = "old"
sew(errors.DesignMismatch)
sewing.designId = design.designId
local ref = {panelId = cut.panelId, cutoutId = first.id}
sewing.requiredPanels = {ref, ref}
sew(errors.ErrRequestParam)
sewing.requiredPanels = {ref, {panelId = "missing"}}
sew(errors.PanelNotExist)
sewing.requiredPanels[2].panelId = "DelilahBodice_V0_P1"
sew(errors.PanelNotCut)
sewing.requiredPanels = {ref}
sewing.joinId = ""
sew(errors.ErrRequestParam)
sewing.joinId = "a"
for _, invalid in ipairs({-1, 101, math.huge, 0/0}) do
    sewing.quality = invalid
    sew(errors.ErrRequestParam)
end
sewing.quality = 0
sew(0, 0)
sewing.quality = 100
sew(0, 0)
sewing.joinId, sewing.quality = "b", 80
sew(0, 80)
local undo = {designId = design.designId, panelId = cut.panelId,
    cutoutId = first.id, relatedJoinIds = {"a"}}
local function submitUndo(request, expected)
    local before = json:encode(player.gameData)
    local response = {}
    cutting:UndoCut(player, {data = request}, response)
    assert(response.code == expected)
    if expected ~= 0 then
        assert(not response.data and before == json:encode(player.gameData))
    end
    return response.data
end

submitUndo(undo, errors.PanelAlreadyPlaced)
placement.placedOnMannequin = false
place(placement, 0)
assert(not panel.placedOnMannequin and panel.cutX == cut.x and design.sewnJoinQuality.a == 0)
sewing.joinId = "c"
sew(errors.PanelNotPlaced)
assert(getCutout(player, fabricId, first.id) == first)
submitUndo({designId = "old", panelId = cut.panelId}, errors.DesignMismatch)
submitUndo({designId = design.designId, panelId = "missing"}, errors.PanelNotExist)
undo.relatedJoinIds = {"a", "a", "absent"}
local undone = submitUndo(undo, 0)
assert(undone.designId == design.designId and undone.panel == panel)
assert(undone.fabricId == fabricId and undone.cutoutId == first.id)
assert(#undone.removedJoinIds == 1 and undone.removedJoinIds[1] == "a")
submitUndo(undo, errors.PanelNotCut)
assert(not panel.hasBeenCut and not panel.cutoutId and not panel.fabricId)
assert(not design.sewnJoinQuality.a and design.sewnJoinQuality.b == 80)
assert(not player.gameData.cuttingSave.conformCutouts[fabricId])
assert(roll.length == 2.5 and roll.startOffset == 0.5)

-- 重裁后旧撤销失效。整卷用尽、同款重购后仍能撤销旧衣片，不能删掉新卷孔洞。
local second = assert(addCutout(player, cut))
assert(second.id ~= first.id)
sew(errors.CutoutMismatch)
place(placement, errors.CutoutMismatch)
submitUndo(undo, errors.CutoutMismatch)
undo.cutoutId = second.id
-- 从真实购买和丢弃入口验证续购、耗尽及重新入库，不能在测试里手动清理孔洞。
resources:InitPlayer(player)
shop:InitPlayer(player)
local function buy(amount)
    local response = {}
    shop:PurchaseFabric(player, {data = {fabricId = fabricId, amount = amount}}, response)
    assert(response.code == 0)
    return response.data.fabric
end
local function discard(length, expected)
    local response = {}
    storage:DiscardFabricFront(player, {data = {fabricId = fabricId, length = length}}, response)
    assert(response.code == expected)
    return response.data and response.data.fabric, response.data and response.data.removedCutoutIds
end

local otherCut = assert(addCutout(player, {
    designId = design.designId, panelId = "DelilahBodice_V0_P4", fabricId = "LinenCoolGrey",
    x = 0.4, y = 0, angle = 0, maxX = 0.6
}))
local originalPanel = json:encode(panel)
discard(3, errors.FabricNotEnough)
assert(roll.length == 2.5 and roll.startOffset == 0.5)
local partial = discard(0.5, 0)
assert(partial.length == 2 and partial.startOffset == 1)
local extended = buy(2)
assert(extended.length == 4 and extended.startOffset == 1)
assert(storage:GetFabric(player, fabricId) == roll)
assert(getCutout(player, fabricId, second.id) == second and second.x == 1.25)
assert(json:encode(panel) == originalPanel and #cutting:GetLoginData(player).cutouts == 2)

-- 尾差小于 0.1 毫米时也要走整卷清理，不能影响另一种布料或已裁片。
local empty = discard(4 - 0.00005, 0)
assert(empty.fabricId == fabricId and empty.length == 0 and empty.startOffset == 0)
assert(not storage:GetFabric(player, fabricId) and not player.gameData.cuttingSave.conformCutouts[fabricId])
assert(json:encode(panel) == originalPanel and panel.hasBeenCut)
assert(getCutout(player, "LinenCoolGrey", otherCut.id) == otherCut)
assert(#cutting:GetLoginData(player).cutouts == 1)
cut.panelId = "DelilahBodice_V0_P1"
assert(not addCutout(player, cut))
-- 孔洞已经清除，旧卷裁下的衣片仍可以放置和取回。
placement.cutoutId = second.id
placement.placedOnMannequin = true
place(placement, 0)
placement.placedOnMannequin = false
place(placement, 0)
local rebought = buy(3)
assert(rebought.length == 3 and rebought.startOffset == 0 and storage:GetFabric(player, fabricId) ~= roll)
assert(not getCutout(player, fabricId, second.id))
local third = assert(addCutout(player, cut))
local oldRollUndo = submitUndo(undo, 0)
assert(oldRollUndo.panel == panel and oldRollUndo.cutoutId == second.id)
assert(#oldRollUndo.removedJoinIds == 0 and storage:GetFabric(player, fabricId).length == 3)
assert(getCutout(player, fabricId, third.id) == third)

-- 冷读后模拟上一件衣服完工，保留其孔洞和编号。
player.gameData = json:decode(json:encode(player.gameData))
dress:InitPlayer(player)
local loadedDesign = assert(dress:GetCurrentDesign(player))
assert(dress:GetPanel(loadedDesign, cut.panelId).cutoutId == third.id)
dress:EndCurrentDress(player)
submitUndo(undo, errors.DesignNotExist)
place(placement, errors.DesignNotExist)
sew(errors.DesignNotExist)
prepareQuest()
local nextDesign = assert(dress:CreateDesign(player, data))
assert(nextDesign.designId ~= design.designId)
assert(not addCutout(player, cut))
cut.designId = nextDesign.designId
local fourth = assert(addCutout(player, cut))
assert(fourth.id ~= third.id and getCutout(player, fabricId, third.id).patternSize.chest == 86)
assert(not dress:GetCurrentDesign(other))
-- 一批中后面的纸样校验失败时，前面的裁片和孔洞也不能落档。
local batch = {designId = nextDesign.designId, fabricId = fabricId, cuts = {}}
local function submit(expected)
    local before = json:encode(player.gameData)
    local response = {}
    cutting:CompleteCut(player, {data = batch}, response)
    assert(response.code == expected)
    if expected ~= 0 then
        assert(not response.data and before == json:encode(player.gameData))
    end
    return response.data
end
submit(errors.ErrRequestParam)
local a = {panelId = "DelilahBodice_V0_P2", x = 0.5, y = -0.2, angle = 37, maxX = 0.75}
local b = {panelId = "DelilahBodice_V0_P3", x = 1.25, y = 0, angle = 0, maxX = 1.5}
batch.cuts = {a, a}
submit(errors.ErrRequestParam)
batch.cuts = {a, cut}
submit(errors.PanelAlreadyCut)
batch.cuts = {a, b}
batch.designId = design.designId
submit(errors.DesignMismatch)
batch.designId = nextDesign.designId
batch.fabricId = "missing"
submit(errors.FabricNotEnough)
batch.fabricId = fabricId
b.panelId = "missing"
submit(errors.PanelNotExist)
b.panelId = "DelilahBodice_V0_P3"
b.x = math.huge
submit(errors.ErrRequestParam)
b.x = 1.25
b.maxX = math.huge
submit(errors.ErrRequestParam)
b.maxX = 0
submit(errors.ErrRequestParam)
b.maxX = 1.5
local beforeStock = json:encode(player.gameData.storageSave)
local reply = submit(0)
assert(reply.designId == nextDesign.designId and #reply.results == 2)
for i, result in ipairs(reply.results) do
    assert(result.panel.hasBeenCut and result.panel.panelId == batch.cuts[i].panelId)
    assert(result.panel.cutoutId == result.cutout.id and result.cutout.x == batch.cuts[i].x)
    assert(getCutout(player, fabricId, result.cutout.id) == result.cutout)
end
assert(reply.results[1].cutout.id ~= reply.results[2].cutout.id)
assert(json:encode(player.gameData.storageSave) == beforeStock)
submit(errors.PanelAlreadyCut)
-- 孔洞的中心已在丢弃线左侧，但最右端仍在布面内。冷读后继续丢弃到边界才移除。
local holeA, holeB = reply.results[1].cutout, reply.results[2].cutout
player.gameData = json:decode(json:encode(player.gameData))
local active = dress:GetCurrentDesign(player)
local panelA = dress:GetPanel(active, a.panelId)
local beforePanel = json:encode(panelA)
local _, none = discard(0.625, 0)
assert(#none == 0 and getCutout(player, fabricId, holeA.id).maxX == 0.75)
local stockAfter, removed = discard(0.125, 0)
assert(stockAfter.startOffset == 0.75 and #removed == 1 and removed[1] == holeA.id)
assert(not getCutout(player, fabricId, holeA.id) and getCutout(player, fabricId, holeB.id))
assert(json:encode(panelA) == beforePanel)
assert(getCutout(player, "LinenCoolGrey", otherCut.id))
buy(1)
assert(not getCutout(player, fabricId, holeA.id))
submitUndo({designId = active.designId, panelId = a.panelId, cutoutId = holeA.id}, 0)
assert(not panelA.hasBeenCut and storage:GetFabric(player, fabricId).startOffset == 0.75)

-- 多个孔洞越过新起点后一起移除，正在制作和历史设计的衣片都不参与筛选。
local _, ids = discard(1, 0)
assert(#ids == 3 and not player.gameData.cuttingSave.conformCutouts[fabricId])
assert(dress:GetPanel(active, b.panelId).hasBeenCut)
assert(#cutting:GetLoginData(player).cutouts == 1)
assert(not getCutout(player, fabricId, holeB.id))

-- 本次设计跨两种布料，包含已上台、已缝制和孔洞已随布头丢弃的衣片。
local function redesign(id, reason, code)
    local before = json:encode(player.gameData)
    local response = {}
    dress:CloseDressDesign(player, {data = {designId = id, reason = reason}}, response)
    assert(response.code == code)
    if code ~= 0 then
        assert(not response.data and json:encode(player.gameData) == before)
    end
    return response.data
end
local linen = assert(addCutout(player, {
    designId = active.designId, panelId = otherCut.panelId, fabricId = otherCut.fabricId,
    x = 0.8, y = 0, angle = 0, maxX = 1
}))
a.x, a.maxX = 2, 2.25
batch.cuts = {a}
local cotton = submit(0).results[1].cutout
panelA.placedOnMannequin = true
active.sewnJoinQuality.test = 80
local stock = json:encode(player.gameData.storageSave)
redesign(active.designId, "CloseDressDesignReasonNone", errors.ErrRequestParam)
redesign(design.designId, "Redesign", errors.DesignMismatch)
local closedId = active.designId
local closed = redesign(closedId, "Redesign", 0)
assert(closed.designId == closedId and #closed.removedCutoutIds == 2)
local save = player.gameData.dressMakeSave
assert(save.designId == "" and tostring(save.lastDesignId) == closedId)
assert(not next(save.patternSize) and not next(save.mannequinShape))
assert(not next(save.panels) and not next(save.sewnJoinQuality))
assert(save.npcId == "npc" and save.questId == "quest" and save.measurements.chest == 85)
assert(save.bodiceId == data.bodiceId and save.collarId == data.collarId)
assert(save.skirtLayer1Id == data.skirtLayer1Id and save.skirtLayer2Id == data.skirtLayer2Id and save.skirtLayer3Id == "")
assert(save.leftSleeveId == data.leftSleeveId and save.rightSleeveId == data.rightSleeveId)
local deleted = {}
for _, id in ipairs(closed.removedCutoutIds) do deleted[id] = true end
assert(deleted[cotton.id] and deleted[linen.id])
-- 重新设计后仍能从登录数据恢复委托，旧人台、裁片和接缝已清空。
local pending = closed.currentDress
assert(json:encode(pending) == json:encode(dress:GetLoginData(player).currentDesign))
assert(pending.designId == "" and pending.npcId == "npc" and pending.questId == "quest")
assert(pending.measurements.chest == 85 and pending.bodiceId == data.bodiceId)
assert(not pending.patternSize and not pending.mannequinShape and not pending.panels and not pending.sewnJoins)
assert(not dress:GetCurrentDesign(player))
local history = cutting:GetLoginData(player).cutouts
assert(#history == 1 and history[1].id == otherCut.id)
assert(not player.gameData.cuttingSave.conformCutouts[fabricId])
assert(json:encode(player.gameData.storageSave) == stock)
redesign(closedId, "Redesign", errors.DesignNotExist)
local emptyDesign = confirm(data, 0).design
redesign(closedId, "Redesign", errors.DesignMismatch)
assert(#redesign(emptyDesign.designId, "Redesign", 0).removedCutoutIds == 0)
print("PASS design, panels, cut batches, discarded hole boundaries and redesign")
