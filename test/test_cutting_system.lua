-- 在服务端根目录执行 lua54 test/test_cutting_system.lua，使用实际款式配置和存档结构。
dofile("Server/Config/config.path")
package.path = lua_path
package.loaded.skynet = {server = {}}
package.loaded.pb = {}
package.loaded.protoc = {}
package.loaded.Log = {}
local config = require "GameConfig"
local json = require "json"
local db = require "DBData"
local fields = require "PlayerFields"
local dress = require "System.DressMakeSystem"
local storage = require "System.StorageSystem"
local cutting = require "System.CuttingSystem"
for _, name in ipairs({"SValue", "BodiceDefinition", "SkirtDefinition", "CollarDefinition", "SleeveDefinition"}) do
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
    npcId = "npc", questId = "quest",
    measurements = {chest = 85, waist = 65, hips = 90},
    patternSize = {chest = 86, waist = 66, hips = 91},
    mannequinShape = {chest = 0, waist = 0.25, hips = 0.5},
    bodiceId = "DelilahBodice", collarId = "NoCollar", skirtLayer1Id = "FrillSkirt",
    leftSleeveId = "ChanterelleSleeve", rightSleeveId = "NoRightSleeve",
}

-- 错误层级、袖侧和未解锁款式都不能留下半份设计。
data.skirtLayer2Id = "FrillSkirt"
assert(not dress:CreateDesign(player, data))
data.skirtLayer2Id = "RuffleSkirt"
data.rightSleeveId = "ChanterelleSleeve"
assert(not dress:CreateDesign(player, data))
data.rightSleeveId = "NoRightSleeve"
player.gameData.dressMakeSave.allUnlockedBodices.DelilahBodice = nil
assert(not dress:CreateDesign(player, data))
dress:InitPlayer(player)
local design = assert(dress:CreateDesign(player, data))
assert(not dress:CreateDesign(player, data))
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
    fabricId = fabricId, x = 1.25, y = 0.3, angle = 45}
local panel = dress:GetPanel(design, cut.panelId)
assert(not dress:SetPanelPlacement(panel, true))
local first = assert(cutting:AddCutout(player, cut))
assert(first.componentType == "Bodice" and first.panelId == cut.panelId)
assert(panel.hasBeenCut and panel.cutX == cut.x and panel.cutoutId == first.id)
assert(first.patternSize ~= design.patternSize and first.mannequinShape ~= design.mannequinShape)
assert(not cutting:AddCutout(player, cut) and not cutting:GetCutout(other, fabricId, first.id))
assert(dress:SetPanelPlacement(panel, true))
assert(dress:SetJoinStitched(design, "a", 0) and not dress:SetJoinStitched(design, "a", 50))
assert(dress:SetJoinStitched(design, "b", 80))
local undo = {designId = design.designId, panelId = cut.panelId,
    cutoutId = first.id, relatedJoinIds = {"a"}}
assert(not cutting:RemoveCutout(player, undo))
assert(dress:SetPanelPlacement(panel, false))
assert(cutting:RemoveCutout(player, undo) == panel)
assert(not panel.hasBeenCut and not panel.cutoutId and not panel.fabricId)
assert(not design.sewnJoinQuality.a and design.sewnJoinQuality.b == 80)
assert(not player.gameData.cuttingSave.conformCutouts[fabricId])
assert(roll.length == 2.5 and roll.startOffset == 0.5)

-- 重裁后旧撤销失效。整卷用尽、同款重购后仍能撤销旧衣片，不能删掉新卷孔洞。
local second = assert(cutting:AddCutout(player, cut))
assert(second.id ~= first.id and not cutting:RemoveCutout(player, undo))
undo.cutoutId = second.id
player.gameData.storageSave.allFabrics[fabricId] = nil
cutting:RemoveFabricCutouts(player, fabricId)
assert(panel.hasBeenCut and not cutting:GetCutout(player, fabricId, second.id))
cut.panelId = "DelilahBodice_V0_P1"
assert(not cutting:AddCutout(player, cut))
storage:AddFabric(player, fabricId, 3)
local third = assert(cutting:AddCutout(player, cut))
assert(cutting:RemoveCutout(player, undo) == panel)
assert(cutting:GetCutout(player, fabricId, third.id) == third)

-- 冷读后重新设计，历史孔洞和编号仍保留。
player.gameData = json:decode(json:encode(player.gameData))
dress:InitPlayer(player)
assert(dress:GetPanel(dress:GetCurrentDesign(player), cut.panelId).cutoutId == third.id)
assert(dress:ClearDesign(player, design.designId))
local nextDesign = assert(dress:CreateDesign(player, data))
assert(nextDesign.designId ~= design.designId and not dress:ClearDesign(player, design.designId))
assert(not cutting:AddCutout(player, cut))
cut.designId = nextDesign.designId
local fourth = assert(cutting:AddCutout(player, cut))
assert(fourth.id ~= third.id and cutting:GetCutout(player, fabricId, third.id).patternSize.chest == 86)
assert(not dress:GetCurrentDesign(other))
print("PASS design, panels and permanent cutouts")
