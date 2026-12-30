local skynet = require "skynet"
local oo = require "Class"
local pb = require "pb"
local errorInfo = require "ErrorInfo"
local errorCode = errorInfo.ErrorCode
require "TableUtility"
local DressCollectionSystem = oo.class()
local maxPageSize = 20

function DressCollectionSystem:InitPlayer(player)
    -- 排序索引只在本次会话中使用，打开图册时再建立。
    player.tmpData.dressOrder = nil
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
    if not dress then
        return nil, false, errorCode.DressNotExist
    end
    local title = trimName(name)
    if title == "" then
        return nil, false, errorCode.DressNameEmpty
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

local function buildSummary(dress)
    return {dressId = dress.dressId, name = dress.name, createdAt = dress.createdAt}
end

-- 图册只追加作品。按时间和编号升序排列一次，倒序翻页时反向取值。
local function getDressOrder(player)
    local save = player.gameData.dressCollectionSave
    local order = player.tmpData.dressOrder
    if order and #order == save.lastDressId then
        return order
    end

    -- 缓存作品引用，改名后可直接读到新名称，无需复制裁片或重新排序。
    order = {}
    for _, dress in pairs(save.allDresses) do
        order[#order + 1] = dress
    end
    table.sort(order, function(a, b)
        if a.createdAt == b.createdAt then
            return a.dressId < b.dressId
        end
        return a.createdAt < b.createdAt
    end)
    player.tmpData.dressOrder = order
    return order
end

function DressCollectionSystem:GetDressCollection(player, c2sData, s2cData)
    local request = pb.decode("C2SGetDressCollection", c2sData.data)
    local offset, limit = request.offset or 0, request.limit or 0
    if offset < 0 or limit < 1 or limit > maxPageSize then
        s2cData.code = errorCode.ErrRequestParam
        return
    end

    local total = self:GetDressCount(player)
    local dresses = {}
    if offset < total then
        local order = getDressOrder(player)
        -- 协议偏移从 0 开始，列表仅组装本页的作品摘要。
        for i = offset, math.min(offset + limit, total) - 1 do
            local index = request.newestFirst and total - i or i + 1
            dresses[#dresses + 1] = buildSummary(order[index])
        end
    end
    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CGetDressCollection", {
        totalCount = total,
        offset = offset,
        dresses = dresses
    })
end

function DressCollectionSystem:GetDressDetail(player, c2sData, s2cData)
    local request = pb.decode("C2SGetDressDetail", c2sData.data)
    local dress = self:GetDress(player, request.dressId)
    if not dress then
        s2cData.code = errorCode.DressNotExist
        return
    end

    -- 只读取本玩家入册时的外观，原布卷或孔洞已清除也能还原布纹。
    local panels = {}
    for _, panel in pairs(dress.panels) do
        panels[#panels + 1] = table.deeoCopy(panel)
    end
    table.sort(panels, function(a, b) return a.panelId < b.panelId end)
    local detail = {
        summary = buildSummary(dress),
        selection = {
            bodiceId = dress.bodiceId,
            collarId = dress.collarId,
            skirtLayer1Id = dress.skirtLayer1Id,
            skirtLayer2Id = dress.skirtLayer2Id,
            skirtLayer3Id = dress.skirtLayer3Id,
            leftSleeveId = dress.leftSleeveId,
            rightSleeveId = dress.rightSleeveId
        },
        mannequinShape = table.deeoCopy(dress.mannequinShape),
        panels = panels
    }
    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CGetDressDetail", {dress = detail})
end

function DressCollectionSystem:RenameDress(player, c2sData, s2cData)
    local request = pb.decode("C2SRenameDress", c2sData.data)
    local dress, _, err = self:SetDressName(player, request.dressId, request.name)
    if not dress then
        s2cData.code = err
        return
    end

    -- 重复提交相同名称时也返回最终值，方便客户端同步列表和详情缓存。
    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CRenameDress", {dressId = dress.dressId, name = dress.name})
end

skynet.server.dressCollectionSystem = DressCollectionSystem
return DressCollectionSystem
