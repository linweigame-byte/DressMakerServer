local skynet = require "skynet"
local oo = require "Class"
local gameCmd = require "GameCmd"
local json = require "json"
local sqlUrl = require "SqlUrl"
local log = require "Log"
local dataType = require "DataType"
local errorInfo = require "ErrorInfo"
local redisKeyUrl = require "RedisKeyUrl"
local redisCache = require "RedisCache"
local serverId = tonumber(skynet.getenv "serverId")
local clusterServer = require "ClusterServer"
local serverManage = require "ServerManage"
local socket = require "skynet.socket"
local pb = require "pb"
local accountCenter = require "AccountCenter"
local playerCenter = require "PlayerCenter"
local playerRecord = require "PlayerRecord"
local test = require "Test"
local game2GameCMD = require "Game2GameCMD"
local toAllGameCMD = require "ToAllGameCMD"
local gm = require "Gm"
local personal = require "Personal"
local resourceSystem = require "System.ResourceSystem"
local storageSystem = require "System.StorageSystem"
local shopSystem = require "System.ShopSystem"
local dressMakeSystem = require "System.DressMakeSystem"
local cuttingSystem = require "System.CuttingSystem"
local npcSystem = require "System.NPCSystem"
local dressCollectionSystem = require "System.DressCollectionSystem"

local GameServer = oo.class(clusterServer)
GameServer.per5MinTotalLoginCount = 300 -- 每5分钟连接数

-- 初始化
function GameServer:Init()

    self.lastLoginCount = 0
    self.preLoginUser = {}
    self.last5MinTotalLoginCount = 0

    -- 中心服将会收到的游戏服数据
    self.serverInfo.playerCount = {}
    self.serverInfo.playerCount.playing = 0 -- 在线玩家数量
    self.serverInfo.playerCount.offline = 0 -- 离线玩家数量
    self.serverInfo.pre5MinLoginCount = 0 -- 每5分钟登陆次数
    self.serverInfo.loginCount = 0 -- 启动服务后总共登录次数
    self.serverInfo.needPlayerCount = 0 -- 需要多少玩家进入该服务器（方便测试压力）
    self.serverInfo.startTime = os.date("%Y-%m-%d %H:%M:%S", skynet.GetTime()) -- 启动服务器时间
    self.serverInfo.version = skynet.server.redis:get(redisKeyUrl.GameServerVersion) -- 服务器版本

    -- 充值服
    self.cachePayFailedAccount = {} -- 缓存充值失败的玩家
    local redisKey = redisKeyUrl.PayServerPayFailedAccountSet
    local redisData = skynet.server.redis:smembers(redisKey)
    for k, v in pairs(redisData) do
        self.cachePayFailedAccount[v] = true
        log.info(string.format("从redis中获取充值失败的缓存 帐号 %s", v))
    end

    -- 官网充值服
    self.cacheOfficialPayFailedAccount = {} -- 缓存充值失败的玩家
    local redisKey = redisKeyUrl.PayServerOfficialPayFailedAccountSet
    local redisData = skynet.server.redis:smembers(redisKey)
    for k, v in pairs(redisData) do
        self.cacheOfficialPayFailedAccount[v] = true
        log.info(string.format("从redis中获取官网充值失败的缓存 帐号 %s", v))
    end

    -- 初始化存储指令enum和函数指针
    -- 作弊器指令
    self.CheatCMD = {}

    -- 游戏指令
    self.GameCMD = {}
    self.GameCMD[pb.enum("MsgType", "Ping")] = {self, self.Ping}
    self.GameCMD[pb.enum("MsgType", "DeleteArchive")] = {self, self.DeleteArchive}
    self.GameCMD[pb.enum("MsgType", "WatchAD")] = {self, self.WatchAD}
    self.GameCMD[pb.enum("MsgType", "PurchaseAccessory")] = {shopSystem, shopSystem.PurchaseAccessory}
    self.GameCMD[pb.enum("MsgType", "PurchaseFabric")] = {shopSystem, shopSystem.PurchaseFabric}
    self.GameCMD[pb.enum("MsgType", "DiscardFabricFront")] = {storageSystem, storageSystem.DiscardFabricFront}
    self.GameCMD[pb.enum("MsgType", "ConfirmDressDesign")] = {dressMakeSystem, dressMakeSystem.ConfirmDressDesign}
    self.GameCMD[pb.enum("MsgType", "SetPanelPlaced")] = {dressMakeSystem, dressMakeSystem.SetPanelPlaced}
    self.GameCMD[pb.enum("MsgType", "CompleteSewing")] = {dressMakeSystem, dressMakeSystem.CompleteSewing}
    self.GameCMD[pb.enum("MsgType", "CloseDressDesign")] = {dressMakeSystem, dressMakeSystem.CloseDressDesign}
    self.GameCMD[pb.enum("MsgType", "StartDressQuest")] = {dressMakeSystem, dressMakeSystem.StartDressQuest}
    self.GameCMD[pb.enum("MsgType", "FinishDress")] = {dressMakeSystem, dressMakeSystem.FinishDress}
    self.GameCMD[pb.enum("MsgType", "CompleteCut")] = {cuttingSystem, cuttingSystem.CompleteCut}
    self.GameCMD[pb.enum("MsgType", "UndoCut")] = {cuttingSystem, cuttingSystem.UndoCut}
    self.GameCMD[pb.enum("MsgType", "ConfirmNPCMeasurements")] = {npcSystem, npcSystem.ConfirmNPCMeasurements}
    self.GameCMD[pb.enum("MsgType", "GetDressCollection")] = {dressCollectionSystem, dressCollectionSystem.GetDressCollection}
    self.GameCMD[pb.enum("MsgType", "GetDressDetail")] = {dressCollectionSystem, dressCollectionSystem.GetDressDetail}
    self.GameCMD[pb.enum("MsgType", "RenameDress")] = {dressCollectionSystem, dressCollectionSystem.RenameDress}

    -- 游戏到游戏指令
    self.Game2GameCMD = {}

    -- 给所有游戏服发送的指令
    self.ToAllGameCMD = {}
end

-- 跨天
function GameServer:OnNewDay()

end

-- 1秒Timer
function GameServer:On1SecTimer()

end

-- 5秒TimerA
function GameServer:On5SecTimer()
    self:StatData()
    -- self:IsTimeOut()
end

-- 接收集群数据
function GameServer:ClusterRecv(...)
    local cmd, c2sData = ...
    local s2cData = {}
    s2cData.code = errorInfo.Suc
    s2cData.data = {}

    if self.Center2All_ServerManageCmd == cmd then -- 中心服集群消息
        skynet.server.serverManage:DoManageCmd(c2sData, s2cData)
    elseif self.Center2All_SyncClusterInfo == cmd then -- 同步服务器信息
        self:RecvSyncClusterInfo(c2sData)
    elseif self.Center2All_SyncServerConfig == cmd then -- 同步服务器配置
        self:RecvSyncServerConfig(c2sData)
    elseif self.Center2All_WebMsg == cmd then -- Web消息
        self:WebMsg(c2sData, s2cData)
    elseif self.Moniter2All_AddIPToBlack == cmd then -- 添加黑名单
        self:RecvAddIPToBlack(c2sData)
    elseif self.Route2Game_QueryUserOnline == cmd then -- 路由服集群消息
        self:RecvQueryUserOnline(c2sData, s2cData)
    elseif self.Route2Game_UserLoginToken == cmd then
        self:RecvUserLoginToken(c2sData)
    elseif self.Pay2Game_AddPayInfo == cmd then
        self:AddPayInfo(c2sData, s2cData)
    elseif self.Pay2Game_CacheFailedAccount == cmd then
        self:CacheFailedAccount(c2sData, s2cData)
    elseif self.GameToGame_NetMsg == cmd then
        self:RecvNetMsg(c2sData, s2cData)
    elseif self.GameToGame_SyncOnlineGroup == cmd then
        self:RecvSyncOnlineGroup(c2sData)
    elseif self.GameToGame_DelPayFailedCache == cmd then
        self:RecvDelPayFailedCache(c2sData)
    elseif self.Pay2Game_OfficialPayFailedAccount == cmd then
        self:OfficialPayFailedAccount(c2sData, s2cData)
    elseif self.Pay2Game_OfficialAddPayInfo == cmd then
        self:OfficialAddPayInfo(c2sData, s2cData, true)
    elseif self.GameToGame_DelOfficialPayFailedCache == cmd then
        self:RecvDelOfficialPayFailedCache(c2sData)
    elseif self.ToAllGameServer_SendCMD == cmd then
        self:ToAllGSendCMD(c2sData, s2cData)
    elseif self.GameToGame_SendCMD == cmd then
        self:G2GSendCmd(c2sData, s2cData)
    else
        log.warning(string.format("集群服务器 消息接口 %d 不存在", cmd))
        s2cData.code = errorInfo.ErrorCode.NoExistInterface
    end

    log.info(string.format("集群服 执行命令 %d 返回消息状态 %d ", cmd, s2cData.code))
    return s2cData
end

-- 游戏服之间的指令转发
function GameServer:G2GSendCmd(c2sData, s2cData)
    function Do()
        local userId = c2sData.userId
        local cmd = c2sData.cmd
        local data = c2sData.data

        local player = playerCenter:GetPlayer(userId)
        if player ~= nil then
            local func = self.Game2GameCMD[cmd]
            if func ~= nil then
                func[2](func[1], player, data)
            else
                log.error(string.format("g2g cmd(%s) not exist!", cmd))
            end
        end

        return true
    end

    if skynet.server.gameConfig:IsTest() then
        Do()
    else
        local isDo, callData = pcall(Do)
        local sendMsg, sendLen = 0, 0
        if not isDo then
            log.error("GameServer 内部错误", callData, skynet.server.common:TableToString(c2sData))
            -- self:SendErrorInfoToCenter( s2cData.code , "内部错误")
        end
    end
end

-- 往所有游戏服发送指令
function GameServer:ToAllGSendCMD(c2sData, s2cData)
    function Do()
        local cmd = c2sData.cmd
        local data = c2sData.data

        local func = self.ToAllGameCMD[cmd]
        if func ~= nil then
            func[2](func[1], data)
        else
            log.error(string.format("to all GameServer cmd(%s) not exist!", cmd))
        end

        return true
    end

    if skynet.server.gameConfig:IsTest() then
        Do()
    else
        local isDo, callData = pcall(Do)
        local sendMsg, sendLen = 0, 0
        if not isDo then
            log.error("GameServer 内部错误", callData, skynet.server.common:TableToString(c2sData))
            -- self:SendErrorInfoToCenter( s2cData.code , "内部错误")
        end
    end
end

-- 向服务器在线在玩家发送世界聊天消息
function GameServer:SendWorldChatMsgToOnlinePlayers(c2sData)
    local allPlayers = skynet.server.playerCenter:GetPlayerList()
    for userId, playerInfo in pairs(allPlayers) do
        -- 判断玩家是否已解锁联盟
        if playerInfo.player.basicInfo.accountStatus ~= dataType.AccountStatus_Black and
            playerInfo.player.gameData.GameProgress.unlockGameSystem[gameSystemType.League] ~= nil then
            self:SendMsgToUser(userId, "ChatSystemReceiveMsg", c2sData)
        end
    end
end

-- 接收客户端TCP数据
function GameServer:TcpRecv(c2sData, s2cData)
    -- 客户端按请求命令号分发回调，提前返回和异常也需要保留原命令号。
    s2cData.cmd = c2sData.cmd
    function Do()
        -- 对命令的范围进行验证，不满足条件的就反回
        if pb.enum("MsgType", "CMD_C2S_Archive") == c2sData.cmd or c2sData.cmd < 1000 or c2sData.cmd > 999999 then
            s2cData.code = errorInfo.ErrorCode.MsgTypeError
            return
        end

        --[[
        if pb.enum("MsgType","CMD_C2S_StoreShow") ~= c2sData.cmd and
            pb.enum("MsgType","CMD_C2S_PetCourseStudy") ~= c2sData.cmd and 
            pb.enum("MsgType","CMD_C2S_PetCourseShow") ~= c2sData.cmd and 
            pb.enum("MsgType","CMD_C2S_PetTravelAccelerate") ~= c2sData.cmd and 
            pb.enum("MsgType","CMD_C2S_PetShopLotteryAccelerate") ~= c2sData.cmd and 
            pb.enum("MsgType","CMD_C2S_CoffeeMergeSupplyClick") ~= c2sData.cmd and 
            pb.enum("MsgType","CMD_C2S_CoffeeMergeSort") ~= c2sData.cmd and 
            pb.enum("MsgType","CMD_C2S_CoffeeMergeAttempt") ~= c2sData.cmd then

            --对IP进行校验
            local errCode = skynet.server.monitor:IsVaildIP( c2sData.addr , c2sData.cmd )
            if errorInfo.Suc ~= errCode then
                s2cData.code  = errCode
                return
            end
        end
        ]]

        local t1 = skynet.GetTime()
        if pb.enum("MsgType", "Login") == c2sData.cmd then -- 用户登陆游戏
            self:UserLogin(c2sData, s2cData)
            log.info(string.format("登陆请求运行时间 %d", skynet.GetTime() - t1))
        else
            c2sData.userId = playerCenter:GetUserIDForSocketId(c2sData.netType, c2sData.socketId)
            if nil == c2sData.userId then
                -- log.warning("该 sokcet 已经不存在，发来的消息不处理",  c2sData.netType , c2sData.socketId )
                -- s2cData.cmd = c2sData.cmd + 1            
                s2cData.code = errorInfo.ErrorCode.NoExistSocketId
                return
            end

            local player = playerCenter:GetPlayer(c2sData.userId)
            if not playerCenter:IsPlaying(c2sData.userId) then
                -- 除了登陆，断线后不接收任何消息
                s2cData.code = errorInfo.ErrorCode.UserOffline
                return
            end

            player:AddMsgHistory(c2sData.cmd, t1)
            playerCenter:Ping(c2sData.userId)
            player.basicInfo.lastGameTime = t1

            log.info(string.format("玩家 %d cmd %d 请求", c2sData.userId, c2sData.cmd))

            -- 判断是否是作弊指令
            if c2sData.cmd > 900000 then
                local whiteInnerIP = "192.168"
                local accountWhite = player.basicInfo.accountStatus == dataType.AccountStatus_White
                local accountInnerIP = string.sub(c2sData.addr, 1, string.len(whiteInnerIP)) == whiteInnerIP

                -- 非白名单，非公司内网ip
                if accountWhite ~= true and accountInnerIP ~= true then
                    -- 作弊指令，但是玩家并不是白名单
                    s2cData.code = errorInfo.ErrorCode.NoRight
                    return
                end

                -- CheatCMD
                local cheatFuncPt = self.CheatCMD[c2sData.cmd]
                if cheatFuncPt ~= nil then
                    cheatFuncPt[2](cheatFuncPt[1], player, c2sData, s2cData)
                else
                    -- 正在游戏中不接收其它消息
                    s2cData.code = errorInfo.ErrorCode.NoUnlockFunc
                    s2cData.cmd = c2sData.cmd
                end

                log.info(string.format("玩家作弊指令 %d cmd %d 返回code %d 运行时间 %d", c2sData.userId,
                    s2cData.cmd or 0, s2cData.code, skynet.GetTime() - t1))
                return
            end

            local gameFuncPt = self.GameCMD[c2sData.cmd]
            if gameFuncPt ~= nil then
                gameFuncPt[2](gameFuncPt[1], player, c2sData, s2cData)
            else
                -- 正在游戏中不接收其它消息
                s2cData.code = errorInfo.ErrorCode.NoUnlockFunc
                s2cData.cmd = c2sData.cmd
            end

            log.info(string.format("玩家 %d cmd %d 返回code %d 运行时间 %d", c2sData.userId, s2cData.cmd or 0,
                s2cData.code, skynet.GetTime() - t1))
        end
    end

    -- local isDo,callData = pcall( Do )
    -- local sendMsg,sendLen = 0,0
    -- if not isDo then
    --     if pb.enum("MsgType","CMD_C2S_PersonalRename") == c2sData.cmd then
    --         log.error("GameServer 内部错误PersonalRename 打印请求数据", c2sData.data) 
    --     else
    --         log.error("GameServer 内部错误",callData , skynet.server.common:TableToString(c2sData)) 
    --         s2cData.cmd = c2sData.cmd + 1
    --         s2cData.code = errorInfo.ErrorCode.InnerError
    --         self:SendErrorInfoToCenter( s2cData.code , "内部错误")
    --     end
    -- end

    if skynet.server.gameConfig:IsTest() then
        Do() -- 测试要删
    else
        local isDo, callData = pcall(Do)
        local sendMsg, sendLen = 0, 0
        if not isDo then
            if pb.enum("MsgType", "CMD_C2S_PersonalRename") == c2sData.cmd then
                log.error("GameServer 内部错误PersonalRename 打印请求数据", c2sData.data)
            else
                log.error("GameServer 内部错误", callData, skynet.server.common:TableToString(c2sData))
                s2cData.code = errorInfo.ErrorCode.InnerError
                self:SendErrorInfoToCenter(s2cData.code, "内部错误")
            end
        end
    end
end

-- redis订阅消息
function GameServer:RedisMsgRecv(...)
    local msg, ch = ...
end

-- 接收用户登陆TOKEN
function GameServer:RecvUserLoginToken(c2sData)
    log.info(string.format("游戏服接收路由服Token信息 平台 %s 帐号 %s Token %s", c2sData.platform,
        c2sData.loginAccount, c2sData.loginToken))
    local platform = c2sData.platform
    local loginAccount = c2sData.loginAccount
    local loginToken = c2sData.loginToken

    if not self.preLoginUser[loginAccount] then
        self.preLoginUser[loginAccount] = {}
    end

    self.preLoginUser[loginAccount].platform = platform
    self.preLoginUser[loginAccount].loginAccount = loginAccount
    self.preLoginUser[loginAccount].loginToken = loginToken
    self.preLoginUser[loginAccount].lastUpdateTime = skynet.GetTime() -- 上一次更新时间
end

-- 接收用户登陆TOKEN
function GameServer:AddPayInfo(c2sData, s2cData)
    local account = c2sData.account
    if not skynet.server.playerCenter:IsExistPlayerForAccount(account) then
        s2cData.code = errorInfo.ErrorCode.NoExistUser
    else
        local player = skynet.server.playerCenter:GetPlayerForAccount(account)
        if not player then
            s2cData.code = errorInfo.ErrorCode.NoExistUser
        else
            -- 发货
            skynet.server.purchaseSystem:ShipFromServer(player, c2sData, json:encode(c2sData))
        end
    end
end

-- 缓存充值失败的帐号信息
function GameServer:CacheFailedAccount(c2sData, s2cData)
    local account = c2sData.account
    self.cachePayFailedAccount[account] = true
    log.info(string.format("新增缓存充值失败的帐号信息 帐号 %s", account))
end

-- 接收游戏服网络消息
function GameServer:RecvNetMsg(c2sData, s2cData)
    local userId = c2sData.userId
    local cmd = c2sData.cmd
    local data = c2sData.data

    self:SendMsgToUser(userId, cmd, c2sData.data)
end

-- 游戏服与游戏服之间群信息同步
function GameServer:RecvSyncOnlineGroup(c2sData)
    local groupOpType = c2sData.groupOpType
    local groupId = c2sData.groupId
    skynet.server.group:SyncOnlineGroupInfo(groupId, groupOpType, false)
end

-- 游戏服与游戏服之间删除支付失败的缓存信息
function GameServer:RecvDelPayFailedCache(c2sData)
    local account = c2sData.account
    self.cachePayFailedAccount[account] = nil
    log.info(string.format("删除缓存充值失败的帐号信息 帐号 %s", account))
end

-- 新增官网充值信息
function GameServer:OfficialAddPayInfo(c2sData, s2cData, isSend)
    local account = c2sData.account
    local items = c2sData.items
    if isSend == nil then
        isSend = true
    end

    -- 是否在线
    if not skynet.server.playerCenter:IsPlayingByAccount(account) then
        s2cData.code = errorInfo.ErrorCode.NoExistUser
        return
    end

    local player = skynet.server.playerCenter:GetPlayerForAccount(account)
    if not player then
        s2cData.code = errorInfo.ErrorCode.NoExistUser
    else
        -- 根据发的数据查找对应的配置
        local cfgDiamondPrice = skynet.server.gameConfig.DiamondPrice
        local cfgEffectives = {}
        for k, v in pairs(cfgDiamondPrice) do
            for _, item in ipairs(items) do
                if tonumber(item.itemId) == v.diamondPackId then
                    table.insert(cfgEffectives, v)
                end
            end
        end

        -- 检查配置 不准确
        if next(cfgEffectives) == nil or #cfgEffectives ~= #items or #items == 0 then
            s2cData.code = errorInfo.ErrorCode.ErrRequestParam
            log.info("官网充值 配置数量不正确 ")
            return
        end

        -- 通知客户端
        local data = {}
        data.officialPayInfos = {}

        -- 循环领取奖励
        for _, item in pairs(items) do

            -- 参数
            local itemId = tonumber(item.itemId)
            local num = tonumber(item.num)

            -- 获取配置
            local cfgEffective = {}
            for _, value in ipairs(cfgEffectives) do
                if value.diamondPackId == itemId then
                    cfgEffective = value
                end
            end

            -- 发货
            local eventId = pb.enum("EnumMoneyChangeEventID", "EventID_122")
            player:GiveReward(cfgEffective.rewardId, eventId, num)

            -- 添加购买记录，方便日志查询
            if player.gameData.officialPayData == nil then
                player.gameData.officialPayData = {}
            end

            if player.gameData.officialPayData[itemId] == nil then
                player.gameData.officialPayData[itemId] = 0
            end

            -- 添加购买记录
            player.gameData.officialPayData[itemId] = player.gameData.officialPayData[itemId] + num

            -- 是否需要推送
            if isSend then
                -- 添加返回值，返回给客户端
                table.insert(data.officialPayInfos, {
                    diamondPackId = itemId,
                    count = num
                })
            end
        end

        if next(data) then
            self:SendMsgToUser(player.userId, "OfficialPayInfo", data)
            log.info(string.format("玩家 %s 成功发放官网充值礼包 %s", player.userId, json:encode(data)))
        end
    end
end

-- 缓存官网充值失败的帐号信息
function GameServer:OfficialPayFailedAccount(c2sData, s2cData)
    local account = c2sData.account
    self.cacheOfficialPayFailedAccount[account] = true
    log.info(string.format("新增缓存官网充值失败的帐号信息 帐号 %s", account))
end

-- 游戏服与游戏服之间删除支付失败的缓存信息
function GameServer:RecvDelOfficialPayFailedCache(c2sData)
    local account = c2sData.account
    self.cacheOfficialPayFailedAccount[account] = nil
    log.info(string.format("删除缓存官网充值失败的帐号信息 帐号 %s", account))
end

-- Web消息
function GameServer:WebMsg(c2sData, s2cData)
    log.info("GameServer-后台发来的消息GS ", skynet.server.common:TableToString(c2sData))

    if c2sData.cmd == "GMAddWhiteList" then
        self:GMAddWhiteList(c2sData)
    elseif c2sData.cmd == "GMRemoveWhiteList" then
        self:GMRemoveWhiteList(c2sData)
    elseif c2sData.cmd == "GMGetAllWhiteList" then
        self:GMGetAllWhiteList(c2sData, s2cData)
    elseif c2sData.cmd == "GMDeleteSave" then
        self:GMDeleteArchive(c2sData, s2cData)
    elseif c2sData.cmd == "GMOldPlayerProcess" then
        if serverId == 100 then
            oldPlayerTool:Process(c2sData, s2cData)
        end
    elseif c2sData.cmd == "GMOldPlayerSaveCorrect" then
        if serverId == 100 then
            oldPlayerTool:CorrectOldSave()
        end
    elseif c2sData.cmd == "GMAddBlackList" then
        self:GMAddBlackList(c2sData, s2cData)
    elseif c2sData.cmd == "GMRemoveBlackList" then
        self:GMRemoveBlackList(c2sData, s2cData)
    end

    skynet.server.gm:WebMsg(c2sData)
end

function GameServer:GMDeleteArchive(c2sData, s2cData)
    local account = c2sData.account
    -- 判断是否在线
    local playerInfo = playerCenter:GetByAccount(account)
    if playerInfo ~= nil and playerInfo.status == playerCenter.Status_Playing then
        local player = playerInfo.player
        player:DeleteArchive()
        skynet.server.rankServer:LeaveRank(player.account)
        skynet.server.redis:hset(redisKeyUrl.GameServerPlayerInfoHeadFrameID, player.account, 1)
        skynet.server.redis:hset(redisKeyUrl.GameServerPlayerInfoHeadID, player.account, 1)
        skynet.server.redis:hset(redisKeyUrl.GameServerPlayerInfoLevel, player.account, 1)
        skynet.server.redis:hset(redisKeyUrl.GameServerPlayerInfoNicName, player.account, "流浪佣兵")
    else
        s2cData.code = errorInfo.ErrorCode.OPFailed
    end
end

-- 获取所有白名单
function GameServer:GMGetAllWhiteList(c2sData, s2cData)
    local allWhiteList = skynet.server.redis:hgetall(redisKeyUrl.RouteWhiteList)
    allWhiteList = redisKeyUrl:CovertTableOriginal(allWhiteList)
    local data = {}
    data.AllWhiteList = allWhiteList
    s2cData.data = data
end

-- 移除白名单
function GameServer:GMRemoveWhiteList(c2sData)
    skynet.server.redis:hdel(redisKeyUrl.RouteWhiteList, c2sData.account)
    -- 玩家是否在线
    local player = skynet.server.playerCenter:GetPlayerByAccount(c2sData.account)
    if player ~= nil then
        player.basicInfo.accountStatus = dataType.AccountStatus_Normal
    end
end

-- 添加白名单（可以使用作弊器）
function GameServer:GMAddWhiteList(c2sData)
    skynet.server.redis:hset(redisKeyUrl.RouteWhiteList, c2sData.account, c2sData.remark)
    -- 玩家是否在线
    local player = skynet.server.playerCenter:GetPlayerByAccount(c2sData.account)
    if player ~= nil then
        player.basicInfo.accountStatus = dataType.AccountStatus_White
    end
end

-- 添加黑名单（无法使用社交功能）
function GameServer:GMAddBlackList(c2sData)
    log.info(string.format("account (%s) add to black list.", c2sData.account))
    skynet.server.redis:sadd(redisKeyUrl.RouteBlackList, c2sData.account)
    -- 玩家是否在线
    local player = skynet.server.playerCenter:GetPlayerByAccount(c2sData.account)
    if player ~= nil then
        player.basicInfo.accountStatus = dataType.AccountStatus_Black
        -- 下发消息
        local data = {}
        data.status = dataType.AccountStatus_Black
        self:SendMsgToUser(player.userId, "AccountStatusChange", data)
    end
end

-- 移除黑名单
function GameServer:GMRemoveBlackList(c2sData)
    skynet.server.redis:srem(redisKeyUrl.RouteBlackList, c2sData.account)
    -- 玩家是否在线
    local player = skynet.server.playerCenter:GetPlayerByAccount(c2sData.account)
    if player ~= nil then
        player.basicInfo.accountStatus = dataType.AccountStatus_Normal
        -- 下发消息
        local data = {}
        data.status = dataType.AccountStatus_Normal
        self:SendMsgToUser(player, "AccountStatusChange", data)
    end
end

-- 添加黑名单
function GameServer:RecvAddIPToBlack(c2sData)
    if c2sData.sendServerId ~= serverId then
        skynet.server.monitor:AddIPBlackList(c2sData.ip)
    end
end

-- 查询用户登陆状态
function GameServer:RecvQueryUserOnline(c2sData, s2cData)
    s2cData.isExistPlayer = playerCenter:IsExistPlayer(c2sData.loginAccount)
end

-- 用户登陆游戏
function GameServer:UserLogin(c2sData, s2cData)
    local t1 = skynet.GetTime()
    local socketId = c2sData.socketId
    c2sData.data = assert(pb.decode("C2SLogin", c2sData.data))

    c2sData.data.configType = ("" ~= c2sData.data.configType and c2sData.data.configType or "Main")

    -- 检查下登录参数是不是全部合法
    local isVaildParam = true
    for k, v in pairs(c2sData.data) do
        isVaildParam = accountCenter:CheckParam(k, v)
        if not isVaildParam then
            s2cData.code = errorInfo.ErrorCode.ErrRequestParam
            return s2cData
        end
    end

    local platform = c2sData.data.platform
    local loginAccount = c2sData.data.loginAccount

    log.info(string.format("平台 %s 玩家 %s 登陆请求 Token %s 硬件码 %s", platform, loginAccount,
        c2sData.data.loginToken, c2sData.data.hardwareCode))

    local redisKey = string.format(redisKeyUrl.RouteServerLoginInfoHash, loginAccount)
    local redisData = skynet.server.redis:hmget(redisKey, "GameServerID", "LoginToken")
    if not redisData or not redisData[1] or not redisData[2] then
        s2cData.code = errorInfo.ErrorCode.NoExistPreLogin
        log.warning(string.format("平台 %s 玩家 %s 不存在预登陆信息", platform, loginAccount))
        return s2cData
    end

    local gameServerId = tonumber(redisData[1])
    local loginToken = redisData[2]
    if gameServerId ~= serverId or loginToken ~= c2sData.data.loginToken then
        s2cData.code = errorInfo.ErrorCode.VerifyJdTokenFailed
        log.warning(string.format("平台 %s 玩家 %s 预登陆不匹配 %s %s", platform, loginAccount, loginToken,
            c2sData.data.loginToken))
        return s2cData
    end

    -- 从帐号模块获取数据
    accountCenter:UserLoginGame(c2sData, s2cData)

    local userData = {}
    if errorInfo.Suc == s2cData.code then
        local playerData = json:decode(s2cData.data.playerData)
        playerCenter:UserEnter(c2sData, playerData)
        local userId = tonumber(playerData.basicInfo.userID)
        userData = playerCenter:GetLoginInfo(userId)
        if not userData then
            s2cData.code = errorInfo.ErrorCode.NoExistUser
            userData = {}
        end
        log.info(string.format("玩家 %s 登陆游戏成功", loginAccount))
    else
        log.info(string.format("玩家 %s 登陆游戏失败", loginAccount))
    end

    self.serverInfo.loginCount = self.serverInfo.loginCount + 1
    s2cData.code = s2cData.code
    s2cData.cmd = pb.enum("MsgType", "Login")
    s2cData.data = assert(pb.encode("S2CLogin", userData))
end

function GameServer:WatchAD(player, c2sData, s2cData)
    local data = {}
    -- data.isSkip = skynet.server.utility:IsPlayerCanSkipAD(player)
    s2cData.cmd = c2sData.cmd
    s2cData.data = assert(pb.encode("S2CWatchAD", data))
end

-- 删档
function GameServer:DeleteArchive(player, c2sData, s2cData)
    player:DeleteArchive()
    s2cData.cmd = c2sData.cmd
    s2cData.data = assert(pb.encode("ProtoEmptyData", {}))
end

-- PING消息
function GameServer:Ping(player, c2sData, s2cData)
    playerCenter:Ping(c2sData.userId)
    local data = {}
    s2cData.cmd = pb.enum("MsgType", "Ping")
    s2cData.data = assert(pb.encode("S2CPing", data))
end

-- 服务器时间
function GameServer:ServerTime(player, c2sData, s2cData)
    local data = {}
    data.serverTime = skynet.GetTime()
    s2cData.cmd = pb.enum("MsgType", "CMD_S2C_ServerTime")
    s2cData.data = assert(pb.encode("S2CServerTime", data))
end

-- 客户端连接断开
function GameServer:UserOffline(netType, socketId)
    local userId = playerCenter:GetUserIDForSocketId(netType, socketId)
    playerCenter:UserOffline(userId, netType, socketId)
end

-- 向用户发送消息
function GameServer:SendMsgToUser(userId, cmd, userData, protoDataType, errorCode)
    local netType, socketId, agentId = playerCenter:GetSocketIdForUserID(userId)
    if -1 == socketId then
        return
    end

    if protoDataType == nil then
        protoDataType = "S2C" .. cmd
    end

    local c2sData = {}
    c2sData.code = (nil == errorCode) and errorInfo.Suc or errorCode
    c2sData.cmd = assert(pb.enum("MsgType", cmd))
    c2sData.data = assert(pb.encode(protoDataType, userData))
    c2sData = assert(pb.encode("S2CMsgData", c2sData))

    if dataType.NetType_Tcp == netType then
        return skynet.call("TcpSocket", "lua", cmd, socketId, c2sData)
    elseif agentId and dataType.NetType_WebSocket == netType then
        return skynet.call("WebSocketAgent", "lua", cmd, socketId, agentId, c2sData)
    end
end

-- 向指定用户发送消息
function GameServer:SendMsgToAccount(account, cmd, userData, protoDataType, errorCode)
    local dbInfo = skynet.server.common:GetRedisDBInfo(account)
    if dbInfo == nil then
        return
    end

    local playerDetail = skynet.server.personal:GetDetail(dbInfo.UserID)

    if playerDetail == nil then
        return
    end

    -- 判断玩家是否是当前的游戏服玩家
    local returnValue = skynet.server.playerCenter:IsSameServer(dbInfo.UserID)
    if returnValue == nil then
        return
    elseif returnValue == true then
        -- 在同一个服务器
        self:SendMsgToUser(dbInfo.UserID, cmd, userData, protoDataType, errorCode)
    elseif returnValue == false then
        -- 不在同一个服务器
        local sendData = {}
        sendData.userId = dbInfo.UserID
        sendData.cmd = cmd
        sendData.data = userData
        self:SendMsgToServer(playerDetail.gameServerId, self.GameToGame_NetMsg, sendData)
    end
end

-- 向指定账号的用户的游戏服发送指令
function GameServer:SendCMDToGameServerByAccount(account, cmd, data)
    local dbInfo = skynet.server.common:GetRedisDBInfo(account)

    if dbInfo == nil then
        -- 不存在账号信息
        return
    end

    self:SendCMDToGameServerByUserId(dbInfo.UserID, cmd, data)
end

-- 向指定UserID的用户的游戏服发送指令
function GameServer:SendCMDToGameServerByUserId(userId, cmd, data)
    local playerDetail = skynet.server.personal:GetDetail(userId)
    if playerDetail.isOnline then
        local sendData = {}
        sendData.userId = userId
        sendData.cmd = cmd
        sendData.data = data
        -- 玩家在线，则发送指令消息
        if skynet.server.playerCenter:IsSameServer(userId) then
            local s2cData = {}
            s2cData.code = errorInfo.ErrorCode.Suc
            self:G2GSendCmd(sendData, s2cData)
        else
            skynet.server.gameServer:SendMsgToServer(playerDetail.gameServerId,
                skynet.server.gameServer.GameToGame_SendCMD, sendData)
        end
    end
end

-- 是否停止服务器
function GameServer:StopServer()
    local playerList = skynet.server.playerCenter:GetPlayerList()
    local c2sData = {}
    local s2cData = {}
    for userId, value in pairs(playerList) do
        log.info("玩家", userId, "服务器强制关闭，已被服务器下线")
        accountCenter:SavePlayerToDB(value.player, false)
    end
end

-- 统计数据
function GameServer:StatData()
    if math.abs(skynet.GetTime() - self.last5MinTotalLoginCount) >= self.per5MinTotalLoginCount then
        self.serverInfo.pre5MinLoginCount = self.serverInfo.loginCount - self.lastLoginCount
        self.lastLoginCount = self.serverInfo.loginCount
        self.last5MinTotalLoginCount = skynet.GetTime()
        log.info(string.format("5分钟共有 %d 次登陆 , 当前总登陆次数 %d",
            self.serverInfo.pre5MinLoginCount, self.serverInfo.loginCount))
    end
    self.serverInfo.playerCount = playerCenter:GetPlayerCount()
end

-- 是否超时
function GameServer:IsTimeOut()
    -- 一旦检查到游戏服务器超时，保存所有玩家数据，进行重启服务
    if self.clusterInfo and self.clusterInfo[serverId] and self.clusterInfo[serverId].status == self.Status_PingTimeout then
        log.info(string.format("游戏服 %d 已经下线，开始保存玩家数据", serverId))
        self:StopServer() -- 停止服务器，保存玩家数据
        self:Restart() -- 向中心服发送重启请求
        log.info(string.format("游戏服 %d 已经下线，结束保存玩家数据", serverId))
    end
end

-- 发送世界聊天消息
function GameServer:SendWorldChatMsgToAllServers(msgData)
    self:SendMsgToAllServers(self.GameToGame_SendWorldChatMsg, msgData)
end

-- 往游戏服发送消息
function GameServer:SendMsgToAllServers(cmd, msgData)
    for k, v in pairs(self.clusterInfo) do
        if self:IsGameServer(k) then
            local serverName = self:GetServerTypeClusterName(k)
            skynet.server.cluster.send(serverName, "@" .. serverName, "ClusterMsg", cmd, msgData)
        end
    end
end

skynet.server.gameServer = GameServer
return GameServer
