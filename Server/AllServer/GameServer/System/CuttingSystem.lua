local skynet = require "skynet"
local oo = require "Class"
require "TableUtility"
local CuttingSystem = oo.class()

function CuttingSystem:GetCutout(player, fabricId, cutoutId)
    local holes = player.gameData.cuttingSave.conformCutouts[fabricId]
    return holes and holes[cutoutId]
end

-- 提交时一次写入孔洞和裁片。客户端负责摆放判定和动画，裁剪不扣布长。
function CuttingSystem:AddCutout(player, cut)
    local dress = skynet.server.dressMakeSystem
    local design = dress:GetCurrentDesign(player)
    if not design or design.designId ~= cut.designId then
        return nil
    end
    local panel = dress:GetPanel(design, cut.panelId)
    if not panel or panel.hasBeenCut then
        return nil
    end
    local fabric = skynet.server.storageSystem:GetFabric(player, cut.fabricId)
    if not fabric or fabric.length <= 0 then
        return nil
    end

    -- 坐标已包含布头偏移。尺寸和人台形状单独留存，重新设计后仍能重建旧孔洞。
    local save = player.gameData.cuttingSave
    local nextId = save.lastCutoutId + 1
    local cutout = {
        id = tostring(nextId),
        fabricId = cut.fabricId,
        componentType = panel.componentType,
        panelId = panel.panelId,
        x = cut.x,
        y = cut.y,
        angle = cut.angle,
        patternSize = table.deeoCopy(design.patternSize),
        mannequinShape = table.deeoCopy(design.mannequinShape)
    }
    local holes = save.conformCutouts[cut.fabricId] or {}
    holes[cutout.id] = cutout
    save.conformCutouts[cut.fabricId] = holes
    save.lastCutoutId = nextId
    dress:SetPanelCut(panel, cutout)
    return cutout
end

function CuttingSystem:RemoveCutout(player, undo)
    local dress = skynet.server.dressMakeSystem
    local design = dress:GetCurrentDesign(player)
    if not design or design.designId ~= undo.designId then
        return nil
    end
    local panel = dress:GetPanel(design, undo.panelId)
    if not panel or not panel.hasBeenCut or panel.placedOnMannequin or panel.cutoutId ~= undo.cutoutId then
        return nil
    end

    -- 原布卷可能已耗尽。只移除原孔洞，保留同款新布上的孔洞和现有布长。
    local all = player.gameData.cuttingSave.conformCutouts
    local holes = all[panel.fabricId]
    if holes then
        holes[panel.cutoutId] = nil
        if not next(holes) then
            all[panel.fabricId] = nil
        end
    end
    dress:ResetPanelCut(design, panel, undo.relatedJoinIds)
    return panel
end

-- 整卷耗尽时只清空该卷的孔洞，已经裁下的衣片仍然可用。
function CuttingSystem:RemoveFabricCutouts(player, fabricId)
    player.gameData.cuttingSave.conformCutouts[fabricId] = nil
end

function CuttingSystem:GetLoginData(player)
    -- 按布料和孔洞 ID 分组的存档展开为列表。重新设计后，历史孔洞仍需独立下发。
    local cutouts = {}
    for _, holes in pairs(player.gameData.cuttingSave.conformCutouts) do
        for _, cutout in pairs(holes) do
            cutouts[#cutouts + 1] = table.deeoCopy(cutout)
        end
    end
    return {cutouts = cutouts}
end

skynet.server.cuttingSystem = CuttingSystem
return CuttingSystem
