local skynet = require "skynet"
local oo = require "Class"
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
    local design = player.gameData.dressMakeSave.currentDesign
    if design.designId then
        return design
    end
end

-- 按所选款式的 zones 建立纸样清单，无领、无袖等空 zones 不产生裁片。
local function addPanels(player, panels, componentType, id, unlocked, layer, isLeft)
    if not id or id == "" then
        return true
    end
    local definition = skynet.server.gameConfig:GetPlayerAllCfg(player, componentType .. "Definition")[id]
    if not definition or not unlocked[id] then
        return false
    end
    if layer and definition.layer ~= layer then
        return false
    end
    if isLeft ~= nil and definition.isLeft ~= isLeft then
        return false
    end

    for _, panelId in ipairs(definition.zones) do
        if panels[panelId] then
            return false
        end
        panels[panelId] = {
            componentType = componentType,
            definitionId = id,
            panelId = panelId,
            hasBeenCut = false,
            placedOnMannequin = false
        }
    end
    return true
end

function DressMakeSystem:CreateDesign(player, data)
    if self:GetCurrentDesign(player) or not data.bodiceId or data.bodiceId == "" then
        return nil
    end

    -- 先在临时表中生成所有裁片，款式无效时不写入半份设计。
    local save = player.gameData.dressMakeSave
    local panels = {}
    if not addPanels(player, panels, "Bodice", data.bodiceId, save.allUnlockedBodices) then
        return nil
    end
    local hasSkirt = false
    for layer = 1, 3 do
        local id = data["skirtLayer" .. layer .. "Id"]
        if id and id ~= "" then
            if not addPanels(player, panels, "Skirt", id, save.allUnlockedSkirts, layer) then
                return nil
            end
            hasSkirt = true
        end
    end
    if not hasSkirt then
        return nil
    end
    if not addPanels(player, panels, "Collar", data.collarId, save.allUnlockedCollars) then
        return nil
    end
    if not addPanels(player, panels, "Sleeve", data.leftSleeveId, save.allUnlockedSleeves, nil, true) then
        return nil
    end
    if not addPanels(player, panels, "Sleeve", data.rightSleeveId, save.allUnlockedSleeves, nil, false) then
        return nil
    end

    local nextId = save.lastDesignId + 1
    local design = {
        designId = tostring(nextId),
        npcId = data.npcId,
        questId = data.questId,
        measurements = table.deeoCopy(data.measurements),
        patternSize = table.deeoCopy(data.patternSize),
        mannequinShape = table.deeoCopy(data.mannequinShape),
        bodiceId = data.bodiceId,
        collarId = data.collarId,
        skirtLayer1Id = data.skirtLayer1Id,
        skirtLayer2Id = data.skirtLayer2Id,
        skirtLayer3Id = data.skirtLayer3Id,
        leftSleeveId = data.leftSleeveId,
        rightSleeveId = data.rightSleeveId,
        panels = panels,
        sewnJoinQuality = {}
    }
    save.lastDesignId = nextId
    save.currentDesign = design
    return design
end

-- 重新设计只清理本件衣服，款式解锁和布料上的永久孔洞独立保留。
function DressMakeSystem:ClearDesign(player, designId)
    local design = self:GetCurrentDesign(player)
    if not design or design.designId ~= designId then
        return false
    end
    player.gameData.dressMakeSave.currentDesign = {}
    return true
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
    for _, id in ipairs(relatedJoinIds or {}) do
        design.sewnJoinQuality[id] = nil
    end
    panel.hasBeenCut = false
    panel.placedOnMannequin = false
    panel.fabricId = nil
    panel.cutoutId = nil
    panel.cutX, panel.cutY, panel.cutAngle = nil, nil, nil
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

function DressMakeSystem:GetLoginData(player)
    local save = player.gameData.dressMakeSave
    local login = {
        unlockedBodiceIds = tableUtility:TableKeys(save.allUnlockedBodices),
        unlockedCollarIds = tableUtility:TableKeys(save.allUnlockedCollars),
        unlockedSkirtIds = tableUtility:TableKeys(save.allUnlockedSkirts),
        unlockedSleeveIds = tableUtility:TableKeys(save.allUnlockedSleeves)
    }

    -- 未确认设计时省略 currentDesign，客户端仍可读取已解锁的款式。
    local design = self:GetCurrentDesign(player)
    if not design then
        return login
    end

    -- 存档按 ID 索引，登录协议按列表下发。复制裁片，避免后续裁剪改写本次登录快照。
    local panels, sewnJoins = {}, {}
    for _, panel in pairs(design.panels) do
        panels[#panels + 1] = table.deeoCopy(panel)
    end
    for joinId, quality in pairs(design.sewnJoinQuality) do
        -- 接缝记录存在就表示已经缝好，0 分也要下发。
        sewnJoins[#sewnJoins + 1] = {joinId = joinId, quality = quality}
    end

    login.currentDesign = {
        designId = design.designId,
        npcId = design.npcId,
        questId = design.questId,
        measurements = table.deeoCopy(design.measurements),
        bodiceId = design.bodiceId,
        collarId = design.collarId,
        skirtLayer1Id = design.skirtLayer1Id,
        skirtLayer2Id = design.skirtLayer2Id,
        skirtLayer3Id = design.skirtLayer3Id,
        leftSleeveId = design.leftSleeveId,
        rightSleeveId = design.rightSleeveId,
        patternSize = table.deeoCopy(design.patternSize),
        mannequinShape = table.deeoCopy(design.mannequinShape),
        panels = panels,
        sewnJoins = sewnJoins
    }
    return login
end

skynet.server.dressMakeSystem = DressMakeSystem
return DressMakeSystem
