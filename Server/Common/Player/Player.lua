local skynet = require "skynet"
local oo = require "Class"
local json =require "json"
local log = require "Log"
local dataType = require "DataType"
local redisKeyUrl = require "RedisKeyUrl"
local pb = require "pb"
local serverId = tonumber(skynet.getenv "serverId")
local Player = oo.class()
local PlayerTempData = require "PlayerTempData"
local tableUtility = require "TableUtility"
local playerFields = require "PlayerFields"
local dbData = require "DBData"

Player.maxLevelLimt = 80

--初始化玩家数据
function Player:ctor( userId , playerData)
    self.userId = userId
    self.account = playerData.basicInfo.accountName
    self.basicInfo =  playerData.basicInfo 
    self.gameData = playerData.gameData 

      --生成临时数据
    local nowTime = skynet.GetTime()
    self.tmpData = {}
    self.tmpData.msgHistory = {}                                --消息历史
    self.tmpData.intoTime = nowTime
end

--内部包数据，线上不能用
function Player:InnerData( player )

end

-- 存档结构已由 DBData 创建或补齐，各系统自行判断是否需要初始化。
function Player:InitNoData()
    skynet.server.resourceSystem:InitPlayer(self)
    skynet.server.storageSystem:InitPlayer(self)
    skynet.server.shopSystem:InitPlayer(self)
    skynet.server.dressMakeSystem:InitPlayer(self)
    skynet.server.npcSystem:InitPlayer(self)
    skynet.server.dressCollectionSystem:InitPlayer(self)
end

--初始化没有的Redis数据
function Player:InitNoRedisData( player , curDetail )
end

--初始化
function Player:Init( c2sData )
    --游戏相关的临时数据,需要先初始化
    self.PlayerTempData = PlayerTempData:ctor()
    self.PlayerTempData:Init()

    local addr = c2sData.addr
    local platform = c2sData.data.platform
    local nowTime = skynet.GetTime()

    self:InitNoData()

    --新的一天
    if self.basicInfo.lastLoginTime ~= 0 and not skynet.server.common:IsSameDay(self.basicInfo.lastLoginTime , nowTime ) then
        self:ResetTodayData(false)
    end

    --新的一周
    if self.basicInfo.lastLoginTime ~= 0 and skynet.server.common:IsNewWeek(self.basicInfo.lastLoginTime) then
        self:ResetWeekData(false)
    end

    --新的一月
    if self.basicInfo.lastLoginTime ~= 0 and skynet.server.common:IsNewMonth(self.basicInfo.lastLoginTime) then
        self:ResetMonthData(false)
    end

    self.basicInfo.lastGameTime = nowTime
    self.basicInfo.lastLoginTime = nowTime
    self.basicInfo.appVersion = c2sData.data.version
    self.basicInfo.gameCgi = c2sData.data.gameCgi

    --判断是否是白名单
    local whiteRedisKey = redisKeyUrl.RouteWhiteList
    local blackRedisKey = redisKeyUrl.RouteBlackList
    local uid = skynet.server.common:Split(self.account, "_")[1]
    
    if self.basicInfo.accountStatus == dataType.AccountStatus_Normal then
        --普通账号

        --判断是否加入了白名单
        if skynet.server.redis:hget(whiteRedisKey, uid) ~= nil or skynet.server.redis:hget(whiteRedisKey, self.account) ~= nil then
            self.basicInfo.accountStatus = dataType.AccountStatus_White
        end

        --判断是否加入了黑名单
        if skynet.server.redis:sismember(blackRedisKey, self.account) then
            self.basicInfo.accountStatus = dataType.AccountStatus_Black
        end
    elseif self.basicInfo.accountStatus == dataType.AccountStatus_White then
        --白名单账号，判断是否已不再是白名单
        if skynet.server.redis:hget(whiteRedisKey, uid) == nil and skynet.server.redis:hget(whiteRedisKey, self.account) == nil then
            self.basicInfo.accountStatus = dataType.AccountStatus_Normal
        end
    elseif self.basicInfo.accountStatus == dataType.AccountStatus_Black then
        --黑名单账号，判断是否已不再是黑名单
        if not skynet.server.redis:sismember(blackRedisKey, self.account) then
            self.basicInfo.accountStatus = dataType.UserStatus_Normal
        end
    end

    if self:IsNewUser() or not skynet.server.redis:exists(string.format(redisKeyUrl.GameServerPersonalDetail, self.userId)) then
        --这里调用初始化个人redis化数据
        skynet.server.personal:InitData(self)
    end
end

--新的一天
function Player:ResetTodayData(isInGame)
    --skynet.server.purchaseSystem:OnDayPass(self)
end

--新的一周
function Player:ResetWeekData(isInGame)
    --skynet.server.purchaseSystem:OnWeekPass(self, isInGame)
end

--新的一月
function Player:ResetMonthData(isInGame)
    --skynet.server.purchaseSystem:OnMonthPass(self, isInGame)
end

--是否为新用户
function Player:IsNewUser()
    if self.basicInfo.isNewPlayer then
        return true
    end
    return false
end

function Player:DeleteArchive()
    self.gameData = {}
    dbData:Traversal(self.gameData, playerFields.InitGameData)
    self:InitNoData()
end

--[[增加登陆历史
function Player:AddLoginHistory( player , platform)
    local data = player.basicInfo.loginHistory
    data.curIndex = data.curIndex + 1
    --最多保存100条
    if data.curIndex > 100 then
        data.curIndex = 1
    end

    data.history[ data.curIndex ] = { serverId = serverId , platform = platform , time = skynet.server.common:GetStrTime(skynet.GetTime())}
end
]]

--是否为审核玩家 true为审核玩家
function Player:IsAudit()
    return self.basicInfo.isAudit
end

--是否为老苹果用户 true为老苹果用户
function Player:IsOldIOS()
    return self.basicInfo.isOldIOS
end

--计算游戏时间
function Player:CalcGameTime()
    local nowTime = skynet.GetTime()
    local gameTime = nowTime - self.tmpData.intoTime
    self.basicInfo.allGameTime = self.basicInfo.allGameTime + gameTime
    self.tmpData.intoTime = nowTime
end

--添加消息历史
function Player:AddMsgHistory( cmd , nowTime )
    --如果没有该命令的消息历史，或者距离上次发送时间超过3秒，则更新时间
    if not self.tmpData.msgHistory[ cmd ] then
        self.tmpData.msgHistory[ cmd ] = {}
        self.tmpData.msgHistory[ cmd ].nowTime = nowTime
        self.tmpData.msgHistory[ cmd ].isInit = true
    end

    local msgHistory = self.tmpData.msgHistory[ cmd ]
    if  nowTime - msgHistory.nowTime > 3  then
        msgHistory.nowTime = nowTime
        msgHistory.isInit = true
    end
end

--是否消息过快
function Player:IsMsgTooFast( cmd )
    --存在命令，并且距离上次发送时间小于等于3秒，就表示消息过快
    local msgHistory = self.tmpData.msgHistory[ cmd ]
    if msgHistory.isInit then
        msgHistory.isInit = false
        return false
    end

    if not msgHistory.isInit and skynet.GetTime() - msgHistory.nowTime <= 3 then
        return true
    end
    return false
end

--计算巡逻产出额外倍率
function Player:GetPatrolBoostRatio()
    local ratio = 0
    local monthCards = self.gameData.GameProgress.purchaseRelated.monthCards
    local goldCardStatus = monthCards[dataType.MonthCardType_Gold]
    if goldCardStatus ~= nil then
        ratio = ratio + 0.15
    end

    local silverCardStatus = monthCards[dataType.MonthCardType_Silver]
    if silverCardStatus ~= nil then
        ratio = ratio + 0.05
    end

    return ratio
end

return Player
