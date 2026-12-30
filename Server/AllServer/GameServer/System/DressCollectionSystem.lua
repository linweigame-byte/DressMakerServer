local skynet = require "skynet"
local oo = require "Class"
require "TableUtility"
local DressCollectionSystem = oo.class()

function DressCollectionSystem:InitPlayer(player)
    -- DressCollectionSave 已初始化空图册和编号，成衣完工入册时才分配新编号。
end

-- 图册从 1 连续编号，只有入册成功时才增加编号。
function DressCollectionSystem:GetDressCount(player)
    return player.gameData.dressCollectionSave.lastDressId
end

function DressCollectionSystem:GetNextDressId(player)
    return player.gameData.dressCollectionSave.lastDressId + 1
end

function DressCollectionSystem:GetDress(player, dressId)
    return player.gameData.dressCollectionSave.allDresses[tostring(dressId)]
end

function DressCollectionSystem:GetDressByDesignId(player, designId)
    local dressId = player.gameData.dressCollectionSave.finishedDesignIds[designId]
    if dressId then
        return self:GetDress(player, dressId)
    end
end

-- 每片保留原布卷上的绝对坐标和角度，布卷耗尽后也能还原花纹。
local function copyAppearance(design)
    local panels = {}
    for panelId, panel in pairs(design.panels) do
        panels[panelId] = {
            panelId = panelId,
            componentType = panel.componentType,
            definitionId = panel.definitionId,
            fabricId = panel.fabricId,
            cutX = panel.cutX,
            cutY = panel.cutY,
            cutAngle = panel.cutAngle
        }
    end
    return {
        mannequinShape = table.deeoCopy(design.mannequinShape),
        bodiceId = design.bodiceId,
        collarId = design.collarId,
        skirtLayer1Id = design.skirtLayer1Id,
        skirtLayer2Id = design.skirtLayer2Id,
        skirtLayer3Id = design.skirtLayer3Id,
        leftSleeveId = design.leftSleeveId,
        rightSleeveId = design.rightSleeveId,
        panels = panels
    }
end

local function trimName(name)
    return (name or ""):match("^%s*(.-)%s*$")
end

-- 制衣系统校验完工条件后调用。第二个返回值表示本次是否新增成衣，
-- 只有新增时才应结束当前制作，避免旧请求清空下一件衣服的进度。
function DressCollectionSystem:AddDress(player, designId, name)
    local existing = self:GetDressByDesignId(player, designId)
    if existing then
        return existing, false
    end
    local design = skynet.server.dressMakeSystem:GetCurrentDesign(player)
    if not design or design.designId ~= designId then
        return nil
    end

    local dress = copyAppearance(design)
    local dressId = self:GetNextDressId(player)
    local title = trimName(name)
    dress.dressId = dressId
    dress.designId = designId
    dress.name = title ~= "" and title or string.format("第 %d 件作品", dressId)
    dress.createdAt = skynet.GetTime()

    local save = player.gameData.dressCollectionSave
    save.allDresses[tostring(dressId)] = dress
    save.finishedDesignIds[designId] = dressId
    save.lastDressId = dressId
    return dress, true
end

-- 返回最终记录及名称是否发生变化，重复提交同名时无需再次更新。
function DressCollectionSystem:SetDressName(player, dressId, name)
    local dress = self:GetDress(player, dressId)
    local title = trimName(name)
    if not dress or title == "" then
        return nil
    end
    if dress.name == title then
        return dress, false
    end
    dress.name = title
    return dress, true
end

function DressCollectionSystem:GetLoginData(player)
    -- 重登时用最近入册的设计编号核对完工结果，成衣列表和外观按需获取。
    local lastId = player.gameData.dressCollectionSave.lastDressId
    local lastDress = self:GetDress(player, lastId)
    return {
        totalCount = self:GetDressCount(player),
        nextDressId = self:GetNextDressId(player),
        lastFinishedDesignId = lastDress and lastDress.designId or "",
        lastFinishedDressId = lastId
    }
end

skynet.server.dressCollectionSystem = DressCollectionSystem
return DressCollectionSystem
