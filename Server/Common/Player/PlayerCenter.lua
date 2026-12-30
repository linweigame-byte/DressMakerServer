local skynet = require "skynet"
local queue = require "skynet.queue"
local mysql = require "skynet.db.mysql"
local oo = require "Class"
local cmd = require "GameCmd"
local json = require "json"
local player = require "Player"
local log = require "Log"
local pb = require "pb"
local sqlUrl = require "SqlUrl"
local playerFields = require "PlayerFields"
local redisKeyUrl = require "RedisKeyUrl"
local errorInfo = require "ErrorInfo"
local dataType = require "DataType"
local cluserServer = require "ClusterServer"
local serverId = tonumber(skynet.getenv "serverId")
local PlayerCenter = oo.class()
local tableUtility = require "TableUtility"

--[[
    大致修改 ，登陆时检查下是否有新字段，然后同步的REDIS中
]]

PlayerCenter.Status_Login = 1 -- 用户已登陆 
PlayerCenter.Status_Playing = 2 -- 用户游戏中
PlayerCenter.Status_Offline = 3 -- 用户掉线

function PlayerCenter:Init()
    self.playerList = {}
    self.sessionQueues = setmetatable({}, { __mode = "v" })
    self.playerAccount2UserId = {}
    self.listAuditUser = {} -- 审核玩家列表
    -- table.insert( self.listAuditUser , "xxx")
end

-- 跨天
function PlayerCenter:OnNewDay()

    for k, v in pairs(self.playerList) do
        -- 非存档玩家才能走这里
        if self.Status_Playing == v.status then
            local isPassWeek = false
            local isPassMonth = false
            v.player:ResetTodayData(true)
            -- 判断是否是新的一周或一月
            if skynet.server.common:IsNewWeek(v.player.basicInfo.lastLoginTime) then
                v.player:ResetWeekData(true)
                isPassWeek = true
            elseif skynet.server.common:IsNewMonth(v.player.basicInfo.lastLoginTime) then
                v.player:ResetMonthData(true)
                isPassMonth = true
            end
            v.player.basicInfo.lastLoginTime = skynet.GetTime()
            skynet.server.redis:hset(redisKeyUrl.GameServerPlayerInfolastLoginTime, v.account, v.player.basicInfo.lastLoginTime)

            -- 发送每日重置的消息
            self:DailyResetDataSend(v.player)
            if isPassWeek then
                self:WeekResetDataSend(v.player)
            end

            if isPassMonth then
                self:MonthResetDataSend(v.player)
            end
        end
    end
end

function PlayerCenter:DailyResetDataSend(player)
    local data = {}
    data.monthCardStatus = {}
    for k, v in pairs(player.gameData.GameProgress.purchaseRelated.monthCards) do
        table.insert(data.monthCardStatus, {
            key = k,
            value = v
        })
    end

    data.refreshablePurchaseTimes = {}
    for k, v in pairs(player.gameData.GameProgress.dailyActives.refreshablePurchaseTimes) do
        table.insert(data.refreshablePurchaseTimes, {
            key = k,
            value = v
        })
    end
    skynet.server.gameServer:SendMsgToUser(player.userId, "DailyReset", data)
end

function PlayerCenter:WeekResetDataSend(player)
    local data = {}
    data.refreshablePurchaseTimes = {}
    for k, v in pairs(player.gameData.GameProgress.dailyActives.refreshablePurchaseTimes) do
        table.insert(data.refreshablePurchaseTimes, {
            key = k,
            value = v
        })
    end

    data.honorShopRound = player.gameData.RankSave.shopRound
    data.prayShopRound = player.gameData.HeroRelated.shopRound
    data.leagueShopRound = player.gameData.LeagueSave.shopRound

    skynet.server.gameServer:SendMsgToUser(player.userId, "WeeklyReset", data)
end

function PlayerCenter:MonthResetDataSend(player)
    local data = {}
    data.refreshablePurchaseTimes = {}
    for k, v in pairs(player.gameData.GameProgress.dailyActives.refreshablePurchaseTimes) do
        table.insert(data.refreshablePurchaseTimes, {
            key = k,
            value = v
        })
    end
    skynet.server.gameServer:SendMsgToUser(player.userId, "MonthlyReset", data)
end

-- 每5秒调一次
function PlayerCenter:On5SecTimer()
    if not cluserServer:IsGameServer(serverId) then
        return
    end
end

-- 关闭SocketId连接
function PlayerCenter:CloseSocket(netType, socketId, agentId)
    local s2cData, retLen = nil, nil
    if dataType.NetType_Tcp == netType then
        s2cData, retLen = skynet.call("TcpSocket", "lua", "KickUserOffline", socketId)
    elseif agentId and dataType.NetType_WebSocket == netType then
        s2cData, retLen = skynet.call("WebSocketAgent", "lua", "KickUserOffline", socketId, agentId)
    end

    if errorInfo.Suc == s2cData.code then
        log.info(string.format("关闭 网络类型 %d 连接 socketId %d 成功", netType, socketId))
        return true
    else
        log.info(string.format("关闭 网络类型 %d 连接 socketId %d 失败", netType, socketId))
        return false
    end
end

-- 是否存在游戏玩家查找帐号
function PlayerCenter:IsExistPlayerForAccount(account)
    account = tostring(account)
    for k, v in pairs(self.playerList) do
        if account == v.account then
            return true
        end
    end
    return false
end

-- 是否存在游戏玩家
function PlayerCenter:IsExistPlayer(account)
    for k, v in pairs(self.playerList) do
        if account == v.account then
            return true
        end
    end
    return false
end

-- 根据account判断玩家是否在线
function PlayerCenter:IsPlayingByAccount(account)
    for k, v in pairs(self.playerList) do
        if account == v.account and v.status == self.Status_Playing then
            log.debug(string.format("玩家 %s 在线,data:%s", account, json:encode(v)))
            return true
        end
    end
    return false
end

-- 玩家是否在线
function PlayerCenter:IsPlaying(userId)
    if self.playerList[userId] and self.Status_Playing == self.playerList[userId].status then
        return true
    end
    return false
end

-- 是否掉线
function PlayerCenter:IsOffline(socketId)
    if self.playerList[socketId] and self.Status_Offline == self.playerList[socketId].status then
        return true
    end
    return false
end

-- 根据帐号获取SocketId
function PlayerCenter:GetSocketIdForAccount(account)
    for k, v in pairs(self.playerList) do
        if account == v.account then
            return k
        end
    end
    return -1
end

-- 根据userId获取SocketId
function PlayerCenter:GetSocketIdForUserID(userId)
    if self:IsPlaying(userId) then
        return self.playerList[userId].netType, self.playerList[userId].socketId, self.playerList[userId].agentId
    end
    return -1, -1
end

-- 根据SocketId获取userId
function PlayerCenter:GetUserIDForSocketId(netType, socketId)
    for k, v in pairs(self.playerList) do
        if netType == v.netType and socketId == v.socketId then
            return v.userId
        end
    end
    return nil
end

-- 获取所有在线玩家列表
function PlayerCenter:GetAllOnlinePlayers()
    local players = {}
    for k, v in pairs(self.playerList) do
        table.insert(players, k)
    end

    return players
end

-- 获取人数信息
function PlayerCenter:GetPlayerCount()
    local countInfo = {}
    countInfo.playing = 0
    countInfo.offline = 0
    for k, v in pairs(self.playerList) do
        if self.Status_Playing == v.status then
            countInfo.playing = countInfo.playing + 1
        elseif self.Status_Offline == v.status then
            countInfo.offline = countInfo.offline + 1
        end
    end
    return countInfo
end

-- 每个玩家的登录和掉线共用一把协程锁，不同玩家可以并发处理。
-- queue() 返回一个函数。调用 lock(业务函数, 参数...) 时才会排队，业务执行完自动释放锁。
local function sessionQueue(self, userId)
    local lock = self.sessionQueues[userId]
    if not lock then
        lock = queue()
        self.sessionQueues[userId] = lock
    end
    return lock
end

local function userEnter(self, userId, c2sData, playerData)
    local netType = c2sData.netType
    local socketId = c2sData.socketId
    local addr = c2sData.addr
    local platform = c2sData.data.platform
    local curHardwareCode = tostring(c2sData.data.hardwareCode)
    local account = playerData.basicInfo.accountName

    playerData.basicInfo.userID = userId -- 老版本的还是字符串，这里强制改成数字型
    playerData.basicInfo.isAudit = self:IsAudit(account) -- 是否为审核帐号
    local cfgSValue = skynet.server.gameConfig:GetPlayerAllCfg(playerData, "SValue")
    local nowTime = skynet.GetTime()

    if self.playerList[userId] then
        local oldHardwareCode = tostring(self.playerList[userId].player.basicInfo.hardwareCode)
        local oldNetType = self.playerList[userId].netType
        local oldSocketId = self.playerList[userId].socketId
        local oldAgentId = self.playerList[userId].agentId

        local sameSocket = oldNetType == netType and oldSocketId == socketId
        if self:IsPlaying(userId) and not sameSocket then
            if oldHardwareCode ~= curHardwareCode and "" ~= oldHardwareCode and "" ~= curHardwareCode then
                log.info(string.format("玩家 %d 登陆设备信息不一致 开始顶号 原设备 %s 当前设备码 %s",
                    userId, oldHardwareCode, curHardwareCode))
            end
            skynet.server.gameServer:SendMsgToUser(userId, "OccuAccount", { exitType = 2 })
            self:CloseSocket(oldNetType, oldSocketId, oldAgentId)
        end

        log.info(string.format(
            "玩家 %d socket %d 帐号 %s 重新进入游戏 原 socket %d 当前设备码 %s", userId, socketId,
            account, oldSocketId, curHardwareCode))
        self.playerList[userId].player.basicInfo.hardwareCode = curHardwareCode

        -- 计算在线时间
        self.playerList[userId].player:CalcGameTime()
    else
        playerData.basicInfo.hardwareCode = curHardwareCode
        local newPlayer = player.new(userId, playerData)
        self.playerList[userId] = {}
        self.playerList[userId].player = newPlayer
        log.info(string.format("玩家 %d socket %d 帐号 %s 进入游戏 设备码 %s", userId, socketId, account,
            "" == curHardwareCode and "暂无" or curHardwareCode))
    end

    self.playerAccount2UserId[account] = userId
    self.playerList[userId].netType = netType
    self.playerList[userId].agentId = c2sData.agentId
    self.playerList[userId].socketId = socketId
    self.playerList[userId].platform = platform
    self.playerList[userId].userId = userId
    self.playerList[userId].account = account
    self.playerList[userId].addr = addr
    self.playerList[userId].status = self.Status_Playing
    self.playerList[userId].offlineTime = 0
    self.playerList[userId].pingTime = nowTime
    self.playerList[userId].lastIntervalSaveTime = nowTime -- 上一次间隔保存
    self.playerList[userId].onlineMailList = {} -- 在线发送的邮件列表
    self.playerList[userId].player:Init(c2sData)

    skynet.server.personal:SetDetail(userId, "isOnline", true, "gameServerId", serverId)
end

function PlayerCenter:UserEnter(c2sData, playerData)
    -- 老存档的 ID 可能是字符串，统一转成数字，确保登录和掉线使用同一把锁。
    local userId = tonumber(playerData.basicInfo.userID)
    local lock = sessionQueue(self, userId)

    -- 等上一次登录或掉线处理完成后，再切换连接并更新在线状态。
    -- userEnter 是局部函数，需要显式传入 self。
    return lock(
        userEnter,
        self,
        userId,
        c2sData,
        playerData
    )
end

-- 退出平台
function PlayerCenter:UserExit(userId)
    local netType = self.playerList[userId].netType
    local socketId = self.playerList[userId].socketId
    local account = self.playerList[userId].account
    local agentId = self.playerList[userId].agentId

    self.playerList[userId].lastExitTime = skynet.GetTime()
    skynet.server.redis:hset(redisKeyUrl.GameServerPlayerInfolastExitTime, account, self.playerList[userId].lastExitTime)
    log.info(string.format("-----------------玩家 %d socket %d 帐号 %s 退出游戏:%s", userId, socketId, account,
        self.playerList[userId].player.basicInfo.lastExitTime))

    if self:CloseSocket(netType, socketId, agentId) then
        log.info(string.format("玩家 %d socket %d 帐号 %s 退出游戏", userId, socketId, account))
    else
        log.info(string.format("玩家 %d socket %d 帐号 %s 退出游戏 未成功关闭socket", userId, socketId,
            account))
    end

    self.playerList[userId].player = nil
    self.playerList[userId] = nil
    self.playerAccount2UserId[account] = nil
    skynet.server.playerRecord:Add(userId, dataType.RecordType_3, 0)
    return true
end

-- Ping时间
function PlayerCenter:Ping(userId)
    self.playerList[userId].pingTime = skynet.GetTime()
end

local function userOffline(self, userId, netType, socketId)
    local entry = self.playerList[userId]
    -- 等待期间可能已重登，旧连接的关闭事件和重复通知都应忽略。
    if not self:IsPlaying(userId) or entry.netType ~= netType or entry.socketId ~= socketId then
        return false
    end
    entry.status = self.Status_Offline
    entry.offlineTime = skynet.GetTime()
    entry.lastExitTime = entry.offlineTime
    skynet.server.redis:hset(redisKeyUrl.GameServerPlayerInfolastExitTime, entry.account, entry.lastExitTime)

    skynet.server.personal:SetDetail(userId, "isOnline", false, "gameServerId", 0)
    skynet.server.playerRecord:Add(userId, dataType.RecordType_2, 0)
    log.info(string.format("玩家 %d 掉线", userId))
    return true
end

function PlayerCenter:UserOffline(userId, netType, socketId)
    -- 已离线的玩家无需排队。排队期间状态可能改变，userOffline 拿到锁后会再次检查。
    if not self:IsPlaying(userId) then
        return false
    end

    -- 兼容只传 userId 的调用。排队前记下当前连接，避免重登后误将新连接下线。
    if netType == nil and socketId == nil then
        netType, socketId = self:GetSocketIdForUserID(userId)
    end

    -- 与 UserEnter 共用同一把锁，等正在进行的登录或掉线处理完成。
    local lock = sessionQueue(self, userId)
    local result = lock(
        userOffline,
        self,
        userId,
        netType,
        socketId
    )

    -- 仅本次确实将玩家置为离线时返回 true，心跳超时逻辑据此决定是否关闭连接。
    return result
end

-- 获取玩家数据
function PlayerCenter:Get(userId)
    if not self.playerList[userId] then
        return nil
    end
    return self.playerList[userId]
end

function PlayerCenter:GetByAccount(account)
    local userId = self.playerAccount2UserId[account]
    if userId == nil then
        return nil
    end
    return self:Get(userId)
end

-- 获取玩家数据
function PlayerCenter:GetPlayer(userId)
    userId = tonumber(userId)
    if not self.playerList[userId] then
        return nil
    end
    return self.playerList[userId].player
end

-- 根据账号获取玩家数据
function PlayerCenter:GetPlayerByAccount(account)
    local userId = self.playerAccount2UserId[account]
    if userId == nil then
        return nil
    end

    return self:GetPlayer(userId)
end

-- 获取玩家数据
function PlayerCenter:GetPlayerForAccount(account)
    for k, v in pairs(self.playerList) do
        if account == v.account then
            return v.player
        end
    end
    return nil
end

-- 获取玩家数据列表
function PlayerCenter:GetPlayerList()
    return self.playerList
end

-- 获取当前在线玩家数理
function PlayerCenter:GetOnlineCount()
    return #self.playerList
end

-- 获取玩家登陆数据
function PlayerCenter:GetLoginInfo(userId)
    if not self.playerList[userId] then
        return nil
    end

    local userData = {}
    local player = self.playerList[userId].player

    -- 用户数据
    userData.userId = tonumber(player.basicInfo.userID)
    userData.account = player.basicInfo.accountName
    userData.serverTime = skynet.GetTime()

    -- 各系统只组装登录时需要下发的数据。
    userData.playerData = {
        isNewPlayer = player.basicInfo.isNewPlayer,
        accountStatus = player.basicInfo.accountStatus,
        resourceLoginData = skynet.server.resourceSystem:GetLoginData(player),
        storageLoginData = skynet.server.storageSystem:GetLoginData(player),
        shopLoginData = skynet.server.shopSystem:GetLoginData(player),
        dressMakeLoginData = skynet.server.dressMakeSystem:GetLoginData(player),
        cuttingLoginData = skynet.server.cuttingSystem:GetLoginData(player),
        npcLoginData = skynet.server.npcSystem:GetLoginData(player),
        dressCollectionLoginData = skynet.server.dressCollectionSystem:GetLoginData(player)
    }

    local curDetail = skynet.server.personal:GetDetail(userId)

    -- 兼容redis数据
    player:InitNoRedisData(player, curDetail)
    player.basicInfo.isNewPlayer = false

    return userData
end

-- 是否为相同服务器
function PlayerCenter:IsSameServer(userId)
    local playerInfo = skynet.server.personal:GetDetail(userId)
    if playerInfo and playerInfo.isOnline and playerInfo.gameServerId then
        if serverId == playerInfo.gameServerId then
            return true
        else
            return false
        end
    else
        return nil
    end
end

-- 是否为审核玩家
function PlayerCenter:IsAudit(account)
    for k, v in pairs(self.listAuditUser) do
        if account == v then
            return true
        end
    end
    return false
end

skynet.server.playerCenter = PlayerCenter
return PlayerCenter
