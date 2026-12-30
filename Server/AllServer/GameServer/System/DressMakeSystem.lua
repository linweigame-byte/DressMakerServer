local skynet = require "skynet"
local oo = require "Class"
local pb = require "pb"
local errorInfo = require "ErrorInfo"
local errorCode = errorInfo.ErrorCode
local tableUtility = require "TableUtility"
local DressMakeSystem = oo.class()

local function updateUnlockedStyles(definitions, unlocked)
    for id in pairs(unlocked) do
        if not definitions[id] then
            unlocked[id] = nil
        end
    end
    for id, item in pairs(definitions) do
        if item.initialUnlocked then
            unlocked[id] = true
        end
    end
end

function DressMakeSystem:InitPlayer(player)
    local save = player.gameData.dressMakeSave
    local config = skynet.server.gameConfig
    -- 每次登录补齐配置中默认解锁的款式。
    updateUnlockedStyles(config:GetPlayerAllCfg(player, "BodiceDefinition"), save.allUnlockedBodices)
    updateUnlockedStyles(config:GetPlayerAllCfg(player, "CollarDefinition"), save.allUnlockedCollars)
    updateUnlockedStyles(config:GetPlayerAllCfg(player, "SkirtDefinition"), save.allUnlockedSkirts)
    updateUnlockedStyles(config:GetPlayerAllCfg(player, "SleeveDefinition"), save.allUnlockedSleeves)
    save.isEverInit = true
end

function DressMakeSystem:GetCurrentDesign(player)
    local save = player.gameData.dressMakeSave
    if save.designId ~= "" then
        return save
    end
end

-- 接取委托只校验款式，确认设计时才传入 panels，按 zones 生成纸样。
local function checkStyle(player, panels, componentType, id, unlocked, layer, isLeft)
    if not id or id == "" then
        return
    end
    local definition = skynet.server.gameConfig:GetPlayerAllCfg(player, componentType .. "Definition")[id]
    if not definition then
        return errorCode.NoExistCfg
    end
    if not unlocked[id] then
        return errorCode.StyleLocked
    end
    if (layer and definition.layer ~= layer) or (isLeft ~= nil and definition.isLeft ~= isLeft) then
        return errorCode.ErrRequestParam
    end

    if not panels then
        return
    end
    for _, panelId in ipairs(definition.zones) do
        if panels[panelId] then
            return errorCode.NoExistCfg
        end
        panels[panelId] = {
            componentType = componentType,
            definitionId = id,
            panelId = panelId,
            hasBeenCut = false,
            placedOnMannequin = false
        }
    end
end

-- 顾客读数和制版尺寸均为正数，人台变形参数则允许取 0。
local function validMeasurements(size)
    local function positive(value)
        return value and value > 0 and value < math.huge
    end
    return size and positive(size.chest) and positive(size.waist) and positive(size.hips)
end

local function validShape(shape)
    local function inRange(value)
        return value >= 0 and value <= 1
    end
    return shape and inRange(shape.chest) and inRange(shape.waist) and inRange(shape.hips)
end

-- 初始选款与确认设计共用校验规则：必须有衣身和至少一层裙摆。
local function validateSelection(player, data, panels)
    if not data or not data.bodiceId or data.bodiceId == "" then
        return errorCode.ErrRequestParam
    end

    local save = player.gameData.dressMakeSave
    local err = checkStyle(player, panels, "Bodice", data.bodiceId, save.allUnlockedBodices)
    if err then
        return err
    end

    local hasSkirt = false
    for layer = 1, 3 do
        local id = data["skirtLayer" .. layer .. "Id"]
        if id and id ~= "" then
            err = checkStyle(player, panels, "Skirt", id, save.allUnlockedSkirts, layer)
            if err then
                return err
            end
            hasSkirt = true
        end
    end
    if not hasSkirt then
        return errorCode.ErrRequestParam
    end

    return checkStyle(player, panels, "Collar", data.collarId, save.allUnlockedCollars) or
               checkStyle(player, panels, "Sleeve", data.leftSleeveId, save.allUnlockedSleeves, nil, true) or
               checkStyle(player, panels, "Sleeve", data.rightSleeveId, save.allUnlockedSleeves, nil, false)
end

local function setSelection(save, data)
    save.bodiceId = data.bodiceId
    save.collarId = data.collarId or ""
    save.skirtLayer1Id = data.skirtLayer1Id or ""
    save.skirtLayer2Id = data.skirtLayer2Id or ""
    save.skirtLayer3Id = data.skirtLayer3Id or ""
    save.leftSleeveId = data.leftSleeveId or ""
    save.rightSleeveId = data.rightSleeveId or ""
end

-- 只有当前委托的顾客可以确认量体，设计确认后锁定本单三围。
function DressMakeSystem:SetQuestMeasurements(player, npcId, measurements)
    local save = player.gameData.dressMakeSave
    if save.questId == "" or save.npcId ~= npcId then
        return errorCode.QuestMismatch
    end
    if save.designId ~= "" then
        return errorCode.DesignAlreadyExist
    end
    if not validMeasurements(measurements) then
        return errorCode.ErrRequestParam
    end
    save.measurements = table.deeoCopy(measurements)
end

function DressMakeSystem:CreateDesign(player, data)
    if self:GetCurrentDesign(player) then
        return nil, errorCode.DesignAlreadyExist
    end
    -- 顾客、委托和量体结果来自当前存档，客户端仅提交选款及调整后的人台数据。
    local save = player.gameData.dressMakeSave
    if save.questId == "" then
        return nil, errorCode.QuestMismatch
    end
    if not next(save.measurements) then
        return nil, errorCode.NPCNotMeasured
    end
    if not validMeasurements(data.patternSize) or not validShape(data.mannequinShape) then
        return nil, errorCode.ErrRequestParam
    end

    -- 先在临时表中生成所有裁片，校验通过后才分配设计编号、写入存档。
    local panels = {}
    local err = validateSelection(player, data, panels)
    if err then
        return nil, err
    end

    setSelection(save, data)
    save.lastDesignId = save.lastDesignId + 1
    save.designId = tostring(save.lastDesignId)
    save.patternSize = table.deeoCopy(data.patternSize)
    save.mannequinShape = table.deeoCopy(data.mannequinShape)
    save.panels = panels
    save.sewnJoinQuality = {}
    return save
end

-- 重新设计和完工都要清空人台、裁片及接缝，保留已分配的设计编号计数。
local function clearDesign(save)
    save.designId = ""
    save.patternSize = {}
    save.mannequinShape = {}
    save.panels = {}
    save.sewnJoinQuality = {}
end

-- 重新设计沿用当前委托、顾客三围和已选款式。
function DressMakeSystem:ResetDesign(player, designId)
    local design = self:GetCurrentDesign(player)
    if not design then
        return nil, errorCode.DesignNotExist
    end
    if design.designId ~= designId then
        return nil, errorCode.DesignMismatch
    end

    -- 先按裁片上的孔洞 ID 撤销本次裁剪，再清空纸样。已丢弃的布长不回退。
    local removed = skynet.server.cuttingSystem:RemoveDesignCutouts(player, design)
    clearDesign(design)
    return removed
end

-- 成衣入册后结束本次委托，保留布料上的永久孔洞和已解锁款式。
function DressMakeSystem:EndCurrentDress(player)
    local save = player.gameData.dressMakeSave
    clearDesign(save)
    save.npcId = ""
    save.questId = ""
    save.measurements = {}
    save.bodiceId = ""
    save.collarId = ""
    save.skirtLayer1Id = ""
    save.skirtLayer2Id = ""
    save.skirtLayer3Id = ""
    save.leftSleeveId = ""
    save.rightSleeveId = ""
end

function DressMakeSystem:GetPanel(design, panelId)
    return design.panels[panelId]
end

function DressMakeSystem:SetPanelCut(panel, cutout)
    panel.hasBeenCut = true
    panel.placedOnMannequin = false
    panel.fabricId = cutout.fabricId
    panel.cutoutId = cutout.id
    panel.cutX = cutout.x
    panel.cutY = cutout.y
    panel.cutAngle = cutout.angle
end

-- 撤销后复用原纸样，只清除这张裁片关联的接缝。
function DressMakeSystem:ResetPanelCut(design, panel, relatedJoinIds)
    -- 接缝依赖由客户端配置提供，只返回实际删除的记录，包含质量为 0 的接缝。
    local removed = {}
    for _, id in ipairs(relatedJoinIds or {}) do
        if design.sewnJoinQuality[id] ~= nil then
            design.sewnJoinQuality[id] = nil
            removed[#removed + 1] = id
        end
    end
    panel.hasBeenCut = false
    panel.placedOnMannequin = false
    panel.fabricId = nil
    panel.cutoutId = nil
    panel.cutX, panel.cutY, panel.cutAngle = nil, nil, nil
    return removed
end

function DressMakeSystem:SetPanelPlacement(panel, placed)
    if not panel.hasBeenCut then
        return false
    end
    panel.placedOnMannequin = placed
    return true
end

function DressMakeSystem:SetJoinStitched(design, joinId, quality)
    -- 0 分同样属于已完成的接缝。
    if design.sewnJoinQuality[joinId] ~= nil or not (quality >= 0 and quality <= 100) then
        return false
    end
    design.sewnJoinQuality[joinId] = quality
    return true
end

-- 从接取委托开始就可以恢复选款。重新设计会清空设计编号，但仍保留当前委托。
local function buildDesignData(design)
    if design.questId == "" then
        return nil
    end

    local data = {
        designId = design.designId,
        npcId = design.npcId,
        questId = design.questId,
        bodiceId = design.bodiceId,
        collarId = design.collarId,
        skirtLayer1Id = design.skirtLayer1Id,
        skirtLayer2Id = design.skirtLayer2Id,
        skirtLayer3Id = design.skirtLayer3Id,
        leftSleeveId = design.leftSleeveId,
        rightSleeveId = design.rightSleeveId
    }
    -- 尚未量体时省略三围，避免客户端把空消息当作有效读数。
    if next(design.measurements) then
        data.measurements = table.deeoCopy(design.measurements)
    end
    if design.designId == "" then
        return data
    end

    -- 确认设计后才有制版尺寸、人台形状和制作进度。
    local panels, sewnJoins = {}, {}
    for _, panel in pairs(design.panels) do
        panels[#panels + 1] = table.deeoCopy(panel)
    end
    for joinId, quality in pairs(design.sewnJoinQuality) do
        -- 接缝记录存在就表示已经缝好，0 分也要下发。
        sewnJoins[#sewnJoins + 1] = {
            joinId = joinId,
            quality = quality
        }
    end

    data.patternSize = table.deeoCopy(design.patternSize)
    data.mannequinShape = table.deeoCopy(design.mannequinShape)
    data.panels = panels
    data.sewnJoins = sewnJoins
    return data
end

function DressMakeSystem:GetLoginData(player)
    local save = player.gameData.dressMakeSave
    return {
        unlockedBodiceIds = tableUtility:TableKeys(save.allUnlockedBodices),
        unlockedCollarIds = tableUtility:TableKeys(save.allUnlockedCollars),
        unlockedSkirtIds = tableUtility:TableKeys(save.allUnlockedSkirts),
        unlockedSleeveIds = tableUtility:TableKeys(save.allUnlockedSleeves),
        currentDesign = buildDesignData(save)
    }
end

-- 只从当前顾客的委托中随机选择，存档记录委托配置 ID。
local function pickQuestId(player, npcId)
    local ids = {}
    for _, quest in pairs(skynet.server.gameConfig:GetPlayerAllCfg(player, "Quest")) do
        if quest.npcId == npcId then
            ids[#ids + 1] = quest.id
        end
    end
    if #ids > 0 then
        return ids[math.random(#ids)]
    end
end

function DressMakeSystem:StartDressQuest(player, c2sData, s2cData)
    local request = pb.decode("C2SStartDressQuest", c2sData.data)
    if self:GetCurrentDesign(player) then
        s2cData.code = errorCode.DesignAlreadyExist
        return
    end

    local npcId = request.npcId
    if not npcId or npcId == "" then
        s2cData.code = errorCode.ErrRequestParam
        return
    end
    if not skynet.server.gameConfig:GetPlayerAllCfg(player, "NPC")[npcId] then
        s2cData.code = errorCode.NoExistCfg
        return
    end
    local err = validateSelection(player, request.selection)
    if err then
        s2cData.code = err
        return
    end
    local questId = pickQuestId(player, npcId)
    if not questId then
        s2cData.code = errorCode.NoExistCfg
        return
    end

    -- 校验通过后再替换当前委托。只沿用这位顾客已确认的三围，新顾客从空记录开始。
    local save = player.gameData.dressMakeSave
    save.measurements = skynet.server.npcSystem:GetMeasurements(player, npcId) or {}
    save.npcId = npcId
    save.questId = questId
    setSelection(save, request.selection)

    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CStartDressQuest", {
        currentDress = buildDesignData(save)
    })
end

function DressMakeSystem:ConfirmDressDesign(player, c2sData, s2cData)
    local request = pb.decode("C2SConfirmDressDesign", c2sData.data)
    local design, err = self:CreateDesign(player, request)
    if not design then
        s2cData.code = err
        return
    end

    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CConfirmDressDesign", {
        design = buildDesignData(design)
    })
end

function DressMakeSystem:SetPanelPlaced(player, c2sData, s2cData)
    local request = pb.decode("C2SSetPanelPlaced", c2sData.data)
    local design = self:GetCurrentDesign(player)
    if not design then
        s2cData.code = errorCode.DesignNotExist
        return
    end
    if design.designId ~= request.designId then
        s2cData.code = errorCode.DesignMismatch
        return
    end

    -- 原布卷可能已耗尽，衣片仍可上台。用裁剪编号排除同一纸样重裁前的旧请求。
    local panel = self:GetPanel(design, request.panelId)
    if not panel then
        s2cData.code = errorCode.PanelNotExist
        return
    end
    if panel.hasBeenCut and panel.cutoutId ~= request.cutoutId then
        s2cData.code = errorCode.CutoutMismatch
        return
    end
    if not self:SetPanelPlacement(panel, request.placedOnMannequin) then
        s2cData.code = errorCode.PanelNotCut
        return
    end

    -- 直接设置目标状态，重复提交不会反向切换。取回时保留裁剪记录和接缝质量。
    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CSetPanelPlaced", {
        designId = design.designId,
        panel = panel
    })
end

-- 接缝路径与依赖关系由客户端的款式配置生成，逐一核对提交的衣片仍属于本次裁剪。
local function validateSewing(design, request)
    if not design then
        return errorCode.DesignNotExist
    end
    if design.designId ~= request.designId then
        return errorCode.DesignMismatch
    end
    if request.joinId == "" or not request.requiredPanels or #request.requiredPanels == 0 then
        return errorCode.ErrRequestParam
    end
    local seen = {}
    for _, ref in ipairs(request.requiredPanels) do
        if seen[ref.panelId] then
            return errorCode.ErrRequestParam
        end
        seen[ref.panelId] = true
        local panel = design.panels[ref.panelId]
        if not panel then
            return errorCode.PanelNotExist
        end
        if not panel.hasBeenCut then
            return errorCode.PanelNotCut
        end
        if panel.cutoutId ~= ref.cutoutId then
            return errorCode.CutoutMismatch
        end
        if not panel.placedOnMannequin then
            return errorCode.PanelNotPlaced
        end
    end
end

function DressMakeSystem:CompleteSewing(player, c2sData, s2cData)
    local request = pb.decode("C2SCompleteSewing", c2sData.data)
    local design = self:GetCurrentDesign(player)
    local err = validateSewing(design, request)
    if err then
        s2cData.code = err
        return
    end

    -- 首次完成时写入质量，重复提交沿用原分数。0 分也表示这条接缝已经完成。
    local joinId = request.joinId
    if design.sewnJoinQuality[joinId] == nil and not self:SetJoinStitched(design, joinId, request.quality) then
        s2cData.code = errorCode.ErrRequestParam
        return
    end
    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CCompleteSewing", {
        designId = design.designId,
        sewnJoin = {
            joinId = joinId,
            quality = design.sewnJoinQuality[joinId]
        }
    })
end

function DressMakeSystem:CloseDressDesign(player, c2sData, s2cData)
    local request = pb.decode("C2SCloseDressDesign", c2sData.data)
    if request.reason ~= "Redesign" then
        s2cData.code = errorCode.ErrRequestParam
        return
    end

    local removed, err = self:ResetDesign(player, request.designId)
    if not removed then
        s2cData.code = err
        return
    end

    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CCloseDressDesign", {
        designId = request.designId,
        removedCutoutIds = removed,
        currentDress = buildDesignData(player.gameData.dressMakeSave)
    })
end

-- 接缝完成情况由客户端判断。衣片已裁下后，即使原布卷耗尽也能入册。
local function validateFinishPanels(panels)
    if not next(panels) then
        return errorCode.PanelNotExist
    end
    for _, panel in pairs(panels) do
        if not panel.hasBeenCut or not panel.fabricId or panel.fabricId == "" then
            return errorCode.PanelNotCut
        end
        if not panel.placedOnMannequin then
            return errorCode.PanelNotPlaced
        end
    end
end

function DressMakeSystem:FinishDress(player, c2sData, s2cData)
    local request = pb.decode("C2SFinishDress", c2sData.data)
    local collection = skynet.server.dressCollectionSystem

    -- 只校验本次制作的衣片。上一次完工的重试请求与当前衣片状态无关。
    local design = self:GetCurrentDesign(player)
    if design and design.designId == request.designId then
        local err = validateFinishPanels(design.panels)
        if err then
            s2cData.code = err
            return
        end
    end

    -- AddDress 按设计编号优先查找已入册作品，只在首次入册时结束制作并保留永久孔洞。
    local dress, added = collection:AddDress(player, request.designId, request.name)
    if not dress then
        s2cData.code = design and errorCode.DesignMismatch or errorCode.DesignNotExist
        return
    end
    if added then
        self:EndCurrentDress(player)
    end

    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CFinishDress", {
        designId = dress.designId,
        dress = {dressId = dress.dressId, name = dress.name, createdAt = dress.createdAt},
        totalCount = collection:GetDressCount(player),
        nextDressId = collection:GetNextDressId(player)
    })
end

skynet.server.dressMakeSystem = DressMakeSystem
return DressMakeSystem
