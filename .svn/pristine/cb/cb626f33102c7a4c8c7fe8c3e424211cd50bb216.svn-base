local skynet = require "skynet"
local oo = require "Class"
local gameCmd = require "GameCmd"
local json =require "json"
local log = require "Log"
local sqlUrl = require "SqlUrl"
local playerFields = require "PlayerFields"
local errorInfo = require "ErrorInfo"
local serverId = tonumber(skynet.getenv "serverId")
local clusterServer = require "ClusterServer"
local redisKeyUrl = require "RedisKeyUrl"
local dataType = require "DataType"
local serverManage = require "ServerManage"

local RouteServer = oo.class(clusterServer)

RouteServer.TokenMaxOutTime = 2700               --token最大失效时间（不能乱改，只能2700）

--初始化
function RouteServer:Init()
    self.accountList = {}
    self.lastQueryGameServerInfoTime =  skynet.GetTime()           --上一次查询大厅服时间
    self.minCountGameServerId = 0                   --最少人数游戏服ID
    self.listRoughGameServer = {}                       --轮询游戏服列表
    self.accountBlackList = {}                               --黑名单列表33
    --skynet.server.timer:Add( dataType.Timer_SyncAccountBlackList , 180  , self["SyncAccountBlackList"] , self )
end

--同步账号黑名单列表
function RouteServer:SyncBlackList()
    local redisKey = redisKeyUrl.RouteBlackList
    local listAccount = skynet.server.redis:smembers( redisKey)
    self.accountBlackList = {} 
    for k, account in pairs( listAccount ) do
        --更新新的黑名单
        self.accountBlackList[ account ] = true
    end
    log.info("同步账号黑名单列表 数量" , #listAccount)
end

--跨天
function RouteServer:OnNewDay()
end

--1秒Timer
function RouteServer:On1SecTimer()
    --如果本硬件上存在需要重新的游戏服，那么就帮它重启下
    --[[if self.Status_Restart == v.status and self:IsLocalGameServer( k ) then
        os.execute(string.format("./restart.sh %d", k ))
        log.info(string.format("已经关闭相关进程，开始重启服务器 %d",k ))
    end]]
end

--5秒Timer
function RouteServer:On5SecTimer()
    --[[
    local minOnlineCount = -1         --目前在线服人数
    local curCount = 0                      --当前服人数
    --获取当前硬件最少人数的游戏服ID
    for k, v in pairs( self.clusterInfo ) do
        local pingInterval = v.pingInterval or 5
        if self:IsGameServer( k ) and v.status == self.Status_Running and 10 == math.floor( k / serverId ) and pingInterval <= 6 then                      --分配玩家到运行状态的游戏服
            self.listRoughGameServer[ v.serverId ] = 0
            curCount = v.serverInfo.playerCount.offline + v.serverInfo.playerCount.playing
            if ( -1 == minOnlineCount or curCount < minOnlineCount ) and curCount <= 1200 then  --self.curServerConfig.MaxPlayerCountPerGS
                self.minCountGameServerId = v.serverId
                minOnlineCount = curCount
            end
        end
    end

    --剔除轮询人数最少的游戏服
    self.listRoughGameServer[ self.minCountGameServerId ] = nil
    ]]

    --每5秒新增令牌桶的数量
    if self.curServerConfig.TokenBucketCurCount then
        self.curServerConfig.TokenBucketCurCount = self.curServerConfig.TokenBucketCurCount + self.curServerConfig.TokenBucketAddCount 
        if self.curServerConfig.TokenBucketCurCount > self.curServerConfig.TokenBucketCurCount then
            self.curServerConfig.TokenBucketCurCount = self.curServerConfig.TokenBucketMaxCount
        end
    end
end
 
--接收集群数据
function RouteServer:ClusterRecv(...)
    local cmd , c2sData = ...
    local s2sData = {}
    s2sData.code = errorInfo.Suc

    if self.Center2All_ServerManageCmd == cmd then
        skynet.server.serverManage:DoManageCmd( c2sData , s2sData )
    elseif self.Center2All_SyncClusterInfo == cmd then
        self:RecvSyncClusterInfo( c2sData )
    elseif self.Center2All_SyncServerConfig == cmd then                                                                 --同步服务器配置
        self:RecvSyncServerConfig( c2sData  )
    else
        log.info(string.format("集群服务器 消息接口 %d 不存在", cmd))
        s2sData.code = errorInfo.ErrorCode.NoExistInterface
    end

    log.info(string.format("集群服 执行命令 %d 返回消息状态 %d " , cmd , s2sData.code))
    return s2sData
end

--接收HTTP数据
function RouteServer:HttpRecv( c2sData , url , addr )
    local s2cData = {}
    s2cData.code = errorInfo.Suc
    c2sData.addr = addr

    --禁止进入
    if not self.curServerConfig.IsCanUserEnter then
        s2cData.code  = errorInfo.ErrorCode.ForbidUserLogin
        return s2cData
    end

    --令牌桶数量不足
    if 0 == self.curServerConfig.TokenBucketCurCount then
        s2cData.code  = errorInfo.ErrorCode.TokenCountNotEnough
        return s2cData
    end

    if "GetGateUrl" == url then                   
        self:GetGateUrl( c2sData , s2cData )
    elseif "health" == url then                   
        self:Health( c2sData , s2cData )
    else
        log.info(string.format("Http服务器 消息接口 %s 不存在", url))
        s2cData.code = errorInfo.ErrorCode.NoExistInterface     
    end
    log.info("Http服务器 消息接口 ",url ,"返回信息",s2cData.code)
    return s2cData
end

--获取网关地址
function RouteServer:GetGateUrl( c2sData , s2cData )
    --验证登陆接口参数
    if nil == c2sData or nil == c2sData.platform or nil == c2sData.loginAccount then 
        s2cData.code  = errorInfo.ErrorCode.ErrRequestParam
        return s2cData
    end

    if not c2sData.netType then
        c2sData.netType = dataType.NetType_Tcp
    end

    --黑名单功能
    if self.accountBlackList[ c2sData.loginAccount ] then
        s2cData.code  = errorInfo.ErrorCode.AccountBlackList
        return s2cData    
    end

    --3秒内只能请求一次登录
    local t1 = skynet.GetTime()
    if self.accountList[ c2sData.loginAccount ] and t1 - self.accountList[ c2sData.loginAccount ] <= 3 then
        s2cData.code  = errorInfo.ErrorCode.RequestMsgTooFast
        return s2cData    
    end

    --记录下成功获取的时间
    self.accountList[ c2sData.loginAccount ] = skynet.GetTime()
    
    local gameServerId = nil
    local loginToken = skynet.server.common:RandToken()                          --获取登录token

    local redisKey = string.format( redisKeyUrl.RouteServerLoginInfoHash  , c2sData.loginAccount )
    local isExistLogin = skynet.server.redis:exists( redisKey )
    if nil == isExistLogin then
        s2cData.code  = errorInfo.ErrorCode.NoExistServer
        local errorText = string.format("路由服 %d 找不到玩家 %s 数据" , serverId or 0 , c2sData.loginAccount or "" )
        self:SendErrorInfoToCenter( s2cData.code , errorText)
        return s2cData      
    end

    if isExistLogin then
        --存在玩家的登录信息
        gameServerId = tonumber(skynet.server.redis:hget( redisKey , "GameServerID"))
        if not gameServerId or not self.clusterInfo[ gameServerId ] then
            s2cData.code  = errorInfo.ErrorCode.GetGateUrlFailed
            skynet.server.redis:del(redisKey)
            log.info(string.format("平台 %s 玩家 %s 未找到该游戏服信息1", c2sData.platform , c2sData.loginAccount  ))
            return 
        end
        skynet.server.redis:hset( redisKey , "LoginToken" , loginToken )
    else
        local function GetMinCountGS( isLocal )
            --找个人数最少的游戏服
            local minOnlineCount = -1
            local curCount = 0
            for k, v in pairs(self.clusterInfo) do
                local isAllow = true       --是否允许
                if isLocal and not self:IsLocalGameServer( k ) then
                    isAllow = false
                end

                if isAllow and self:IsGameServer( k ) and v.status == self.Status_Running then                      --分配玩家到运行状态的游戏服
                    curCount = v.serverInfo.playerCount.offline + v.serverInfo.playerCount.playing
                    local pingInterval = v.pingInterval or 5
                    if ( -1 == minOnlineCount or curCount < minOnlineCount ) and pingInterval <= 6 and curCount <= 1200 then  --self.curServerConfig.MaxPlayerCountPerGS
                        gameServerId = v.serverId
                        minOnlineCount = curCount
                    end
                end
            end     
        end
        --优先取本地游戏服
        GetMinCountGS( true )
        if not gameServerId or not self.clusterInfo[ gameServerId ] then
            --没有本地游戏服，再取其它硬件游戏服
            GetMinCountGS( false )
            
            if not gameServerId or not self.clusterInfo[ gameServerId ] then
                log.info(string.format("平台 %s 玩家 %s 未找到该游戏服信息2 ", c2sData.platform , c2sData.loginAccount ))
                s2cData.code  = errorInfo.ErrorCode.GetGateUrlFailed
                return 
            end
        end
        skynet.server.redis:hmset( redisKey , "GameServerID" , gameServerId , "Status" , dataType.LoginStatus_GetToken , "LoginToken" , loginToken , "RecordTime" , skynet.GetTime()) 
    end

    skynet.server.redis:expire( redisKey , self.TokenMaxOutTime )       --设置45分钟过期时间

    --获取相关服务器配置
    local cfgServer = nil
    for k, v in pairs( skynet.server.gameConfig.ClusterServerConfig ) do
        if gameServerId == v.serverId then
            cfgServer = v
            break
        end
    end

    if not cfgServer then
        log.info("未加找相关服的配置" , gameServerId)
        s2cData.code  = errorInfo.ErrorCode.GetGateUrlFailed
        return
    end

    s2cData.loginIP = cfgServer.externalIp
    if dataType.NetType_Tcp == c2sData.netType then
        s2cData.loginPort = cfgServer.tcpPort
    elseif dataType.NetType_WebSocket == c2sData.netType then
        s2cData.loginPort = cfgServer.webSocketPort
        s2cData.loginUrl = cfgServer.webSocketUrl
    end

    s2cData.loginToken = loginToken

    --令牌数量减1
    self.curServerConfig.TokenBucketCurCount = self.curServerConfig.TokenBucketCurCount - 1
    --log.info(string.format("玩家 %s 获得游戏服登陆许可 游戏服 %d 登录Token %s",c2sData.loginAccount , gameServerId , loginToken))
    return 
end

--健康管理
function RouteServer:Health( c2sData , s2cData )
    s2cData.code = 200
end

--发送登陆TOKEN到登陆服务器
function RouteServer:SendTokenToGameServer( serverId , platform , loginAccount , loginToken)
    local clusterMsg = {}
    clusterMsg.platform = platform
    clusterMsg.loginAccount = loginAccount
    clusterMsg.loginToken = loginToken
    self:SendMsgToServer(serverId , self.Route2Game_UserLoginToken , clusterMsg)
end

--验证是否有效(功能废弃)
function RouteServer:Old_IsVerifyValid( c2sData , s2cData )
    for k, v in pairs(self.clusterInfo) do
        if self.monitorServerID == v.serverId and self.Status_Running == v.status then
            --大厅服没有开，就不用网络服验证，直接通过
            s2cData = self:CallMsgToServer( v.serverId , self.Route2Monitor_VerifyValid , c2sData)
            if not s2cData then
                s2cData.code  = errorInfo.ErrorCode.NoExistServer
                log.info(string.format("集群服serverId %d 不在线", serverId))
                return false    
            else
                local isBlack = false 
                if errorInfo.ErrorCode.BlackListAccount == s2cData.code then
                    log.info(string.format("路由服 平台 %s 帐号 %s 在帐号黑名单中" , c2sData.platform , c2sData.loginAccount))
                    isBlack = true
                elseif errorInfo.ErrorCode.BlackListAddr == s2cData.code then
                    log.info(string.format("路由服 平台 %s 帐号 %s 在IP黑名单中" , c2sData.platform , c2sData.loginAccount))
                    isBlack = true
                end

                if isBlack then
                    return false
                else
                    return true
                end
            end
        end
    end
    return true
end

--是否为为同一台硬件下的服务器
function RouteServer:IsLocalGameServer( gameServerId )
    if serverId ~= gameServerId and serverId == math.floor(tonumber(gameServerId) / 10) then
        return true
    else
        return false
    end
end

skynet.server.routeServer = RouteServer
return RouteServer