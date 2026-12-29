local skynet = require "skynet"
local oo = require "Class"
local pb = require "pb"
local errorInfo = require "ErrorInfo"
local errorCode = errorInfo.ErrorCode
require "TableUtility"
local CuttingSystem = oo.class()

function CuttingSystem:GetCutout(player, fabricId, cutoutId)
    local holes = player.gameData.cuttingSave.conformCutouts[fabricId]
    return holes and holes[cutoutId]
end

local function finite(value)
    return value and value > -math.huge and value < math.huge
end

-- 先校验整批，任何一张纸样无效时都不消耗孔洞编号。摆放、重叠和轮廓由客户端判断。
local function validateCuts(player, design, request)
    if not design then
        return errorCode.DesignNotExist
    end
    if design.designId ~= request.designId then
        return errorCode.DesignMismatch
    end
    if not request.cuts or #request.cuts == 0 or request.fabricId == "" then
        return errorCode.ErrRequestParam
    end
    local fabric = skynet.server.storageSystem:GetFabric(player, request.fabricId)
    if not fabric or fabric.length <= 0 then
        return errorCode.FabricNotEnough
    end

    local seen = {}
    for _, cut in ipairs(request.cuts) do
        if seen[cut.panelId] or not finite(cut.x) or not finite(cut.y) or not finite(cut.angle) or not finite(cut.maxX) or
            cut.maxX <= fabric.startOffset then
            return errorCode.ErrRequestParam
        end
        local panel = design.panels[cut.panelId]
        if not panel then
            return errorCode.PanelNotExist
        end
        if panel.hasBeenCut then
            return errorCode.PanelAlreadyCut
        end
        seen[cut.panelId] = true
    end
end

local function addCutout(save, design, panel, fabricId, cut)
    -- 坐标已包含布头偏移。尺寸和人台形状单独留存，重新设计后仍能重建旧孔洞。
    local nextId = save.lastCutoutId + 1
    local cutout = {
        id = tostring(nextId),
        fabricId = fabricId,
        componentType = panel.componentType,
        panelId = panel.panelId,
        x = cut.x,
        y = cut.y,
        angle = cut.angle,
        maxX = cut.maxX, -- 含缝份的最右端，使用固定布料坐标，不随布头移动。
        patternSize = table.deeoCopy(design.patternSize),
        mannequinShape = table.deeoCopy(design.mannequinShape)
    }
    local holes = save.conformCutouts[fabricId] or {}
    holes[cutout.id] = cutout
    save.conformCutouts[fabricId] = holes
    save.lastCutoutId = nextId
    skynet.server.dressMakeSystem:SetPanelCut(panel, cutout)
    return cutout
end

function CuttingSystem:AddCutout(player, cut)
    local design = skynet.server.dressMakeSystem:GetCurrentDesign(player)
    local request = {
        designId = cut.designId,
        fabricId = cut.fabricId,
        cuts = {cut}
    }
    if validateCuts(player, design, request) then
        return nil
    end
    return addCutout(player.gameData.cuttingSave, design, design.panels[cut.panelId], cut.fabricId, cut)
end

function CuttingSystem:CompleteCut(player, c2sData, s2cData)
    local request = pb.decode("C2SCompleteCut", c2sData.data)
    local design = skynet.server.dressMakeSystem:GetCurrentDesign(player)
    local err = validateCuts(player, design, request)
    if err then
        s2cData.code = err
        return
    end

    -- 同一请求内一次写完所有裁片和孔洞，不扣布长，也不等待客户端动画。
    local results = {}
    for i, cut in ipairs(request.cuts) do
        local panel = design.panels[cut.panelId]
        local cutout = addCutout(player.gameData.cuttingSave, design, panel, request.fabricId, cut)
        results[i] = {
            panel = panel,
            cutout = cutout
        }
    end
    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CCompleteCut", {
        designId = design.designId,
        results = results
    })
end

-- 按原孔洞编号删除。布头可能已丢弃，或同款布料已换成新卷。
local function removeHole(all, panel)
    local holes = all[panel.fabricId]
    if not holes or not holes[panel.cutoutId] then
        return false
    end
    holes[panel.cutoutId] = nil
    if not next(holes) then
        all[panel.fabricId] = nil
    end
    return true
end

function CuttingSystem:RemoveDesignCutouts(player, design)
    local all = player.gameData.cuttingSave.conformCutouts
    local removed = {}
    -- 整件重做时已上台、已缝制的裁片也要撤销。历史设计可复用纸样，但孔洞编号各自独立。
    for _, panel in pairs(design.panels) do
        if panel.hasBeenCut and removeHole(all, panel) then
            removed[#removed + 1] = panel.cutoutId
        end
    end
    return removed
end

function CuttingSystem:RemoveCutout(player, undo)
    local dress = skynet.server.dressMakeSystem
    local design = dress:GetCurrentDesign(player)
    if not design then
        return nil, errorCode.DesignNotExist
    end
    if design.designId ~= undo.designId then
        return nil, errorCode.DesignMismatch
    end

    local panel = dress:GetPanel(design, undo.panelId)
    if not panel then
        return nil, errorCode.PanelNotExist
    end
    if not panel.hasBeenCut then
        return nil, errorCode.PanelNotCut
    end
    if panel.placedOnMannequin then
        return nil, errorCode.PanelAlreadyPlaced
    end
    if panel.cutoutId ~= undo.cutoutId then
        return nil, errorCode.CutoutMismatch
    end

    local fabricId = panel.fabricId
    removeHole(player.gameData.cuttingSave.conformCutouts, panel)
    local removed = dress:ResetPanelCut(design, panel, undo.relatedJoinIds)
    return panel, errorInfo.Suc, fabricId, removed
end

function CuttingSystem:UndoCut(player, c2sData, s2cData)
    local request = pb.decode("C2SUndoCut", c2sData.data)
    local panel, code, fabricId, removed = self:RemoveCutout(player, request)
    s2cData.code = code
    if code ~= errorInfo.Suc then
        return
    end

    -- 纸样已经重置，单独返回原布料和孔洞 ID，供客户端清理对应的遮罩。
    s2cData.data = pb.encode("S2CUndoCut", {
        designId = request.designId,
        panel = panel,
        fabricId = fabricId,
        cutoutId = request.cutoutId,
        removedJoinIds = removed
    })
end

-- 部分丢弃只清理完全离开布面的孔洞。跨线孔洞和缺少边界的旧记录不能按中心点推断。
function CuttingSystem:RemoveDiscardedCutouts(player, fabricId, startOffset)
    local all = player.gameData.cuttingSave.conformCutouts
    local holes = all[fabricId]
    if not holes then
        return
    end

    local removed = {}
    for id, hole in pairs(holes) do
        if hole.maxX and hole.maxX <= startOffset then
            holes[id] = nil
            removed[#removed + 1] = id
        end
    end
    if not next(holes) then
        all[fabricId] = nil
    end
    return removed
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
    return {
        cutouts = cutouts
    }
end

skynet.server.cuttingSystem = CuttingSystem
return CuttingSystem
