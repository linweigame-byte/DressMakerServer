local skynet = require "skynet"
local mysql = require "skynet.db.mysql"
local oo = require "Class"
local cmd = require "GameCmd"
local errorInfo = require "ErrorInfo"
local pb = require "pb"
local log = require "Log"
local serverId = tonumber(skynet.getenv "serverId")

local ClusterServer = oo.class()
--中心服简称C 主服简称M 登陆服L 游戏服G

ClusterServer.centerServerID = 0                --中心服
ClusterServer.routeServerMinID = 10        --路由服开始
ClusterServer.routeServerMaxID = 19        --路由服结束
ClusterServer.multiServerMinID = 20          --多功能服开始
ClusterServer.multiServerMaxID = 25          --多功能服结束
ClusterServer.payServerID = 9                   --充值服
ClusterServer.gameServerMinID = 100      --游戏服开始
ClusterServer.gameServerMaxID = 9999     --游戏服结束

--通用消息
ClusterServer.All_Start = 1000
ClusterServer.All_Reg = 1001                                            --注册
ClusterServer.All_Restart = 1002                                        --重启
ClusterServer.All_UnReg = 1003                                        --注销
ClusterServer.All_Ping = 1004                                           --Ping 
ClusterServer.All_SyncServerInfoToCenter = 1005          --同步服务器信息到中心服
ClusterServer.All_ErrorInfo = 1006                                  --错误信息
ClusterServer.All_End = 1999

--中心服消息
ClusterServer.CenterServer_Start = 1100
ClusterServer.Center2All_ServerManageCmd = 1101          --发送管理命令
ClusterServer.Center2All_SyncClusterInfo = 1102             --同步集群服信息
ClusterServer.Center2All_SyncServerConfig = 1103           --同步服务器配置
ClusterServer.Center2All_WebMsg = 1104                          --后台数据
ClusterServer.CenterServer_End = 1199

--路由服消息
ClusterServer.RouteServer_Start = 1200
ClusterServer.Route2Monitor_VerifyValid = 1201                  --验证该连接是否有效
ClusterServer.Route2Game_QueryUserOnline = 1202             --查询用户是否在线
ClusterServer.Route2Game_UserLoginToken = 1203            --发送登陆Token
ClusterServer.RouteServer_End = 1299

--监控服消息
ClusterServer.MoniterServer_Start = 1300
ClusterServer.Moniter2All_AddIPToBlack = 1301                     --添加IP到黑名单
ClusterServer.MoniterServer_End = 1399

--多功能服消息
ClusterServer.MultiServer_Start = 1400
ClusterServer.MultiServer_End = 1499

--榜单服消息
ClusterServer.RankServer_Start = 1500
ClusterServer.RankServer_End = 1599

--充值服消息
ClusterServer.PayServer_Start = 1600
ClusterServer.Pay2Game_AddPayInfo = 1601                             --新增充值信息
ClusterServer.Pay2Game_CacheFailedAccount = 1602               --缓存失败的帐号信息
ClusterServer.PayServer_End = 1699


ClusterServer.Pay2Game_OfficialAddPayInfo = 1701                             --新增官网充值信息
ClusterServer.Pay2Game_OfficialPayFailedAccount = 1700               --缓存官网充值失败的帐号信息


--游戏服消息
ClusterServer.GameServer_Start = 2000
---------------------------------------------------------------------------------------------------------------游戏服发往帐号服消息-----------------------------------------
ClusterServer.GameToMonitor_UpdateUserStatus = 2001             --修改玩家状态 1-正常玩家 2-白名单 3-灰名单 4-黑名单
ClusterServer.GameToPay_GiveFailedAccount = 2002                    --发放失帐号的充值信息
ClusterServer.GameToGame_NetMsg = 2102                                      --游戏服与游戏服之间的消息下发
ClusterServer.GameToGame_SyncOnlineGroup = 2103                                      --游戏服与游戏服之间群信息同步
ClusterServer.GameToGame_DelPayFailedCache = 2104                                      --游戏服与游戏服之间删除支付失败的缓存信息
ClusterServer.GameToGame_DelOfficialPayFailedCache = 2105                                      --游戏服与游戏服之间删除官方充值失败的缓存信息
ClusterServer.GameToGame_SendCMD = 2108                         --游戏服间指令发送
ClusterServer.ToAllGameServer_SendCMD = 2109                    --给所有游戏服发送的指令
--[[
ClusterServer.GameToMulti_GetRedeemBonus = 2100                  --获取兑换码奖励
ClusterServer.GameToMulti_GetMailList = 2101                             --获取邮件列表
ClusterServer.GameToMulti_GetMailBonus = 2102                        --获取邮件奖励
ClusterServer.GameToRank_UpdateScore = 3100                 --更新玩家的分数
ClusterServer.GameToRank_GetRankData = 3101                 --获取排行榜数据
]]

ClusterServer.GameServer_End = 3999

ClusterServer.ToServer_MSG = 4001


--P2P服消息
--ClusterServer.P2P2Game_RankRewardSend = 4001          --P2P服，排位奖励发放
--ClusterServer.P2P2Game_SendWorldMsg = 4002              --P2P服，世界消息
--ClusterServer.P2P2Game_LeagueStageChanged = 4003            --P2P服，争霸赛阶段变化

--Activity服消息
--ClusterServer.Activity2Game_ActivityOver = 5001         --活动服，活动结束

ClusterServer.Status_Running = 1           --服务器运行
ClusterServer.Status_PingTimeout = 2    --PING超时
ClusterServer.Status_Restart = 3             --服务器重启
ClusterServer.Status_Stop = 4                 --服务器停止

function ClusterServer:Init()
    self.clusterInfo = {}                               --集群服所有服务器的信息
    self.serverInfo = {}                                --当前服务器的信息

    self.platformInfo = {}                       --平台信息
    
    self.allServerConfig = {}                   --所有服务器配置
    self.curClusterConfig = {}                 --当前集群配置
    self.curServerConfig = {}                  --当前服务器配置

    self.serverName =  self:GetServerTypeName( serverId )           --服务器名称
    self.isConnectCenter = false            --是否连接中心服
    self.lastSendPingTime = os.time()
    self.lastSyncServerInfoTime = os.time()
    self.isConnectCenterServer = false     --是否连接中心服务器
    self.isForceDisconnectCenter =false   --是否强制断开中心服务器的连接
    self.isTodayDeleteLog = false		--今日是否删除日志
    self.isTodayDeleteDB = false		--今日是否删除数据库无用的记录

    if 0 == serverId then       --中心服由于未收到配置消息，所以没有该值，暂时这样改，后面一起优化
        self.curClusterConfig.DeleteLogDayNum = 5
    end
end

--跨天
function ClusterServer:OnNewDay()
    self.isTodayDeleteLog = false
    self.isTodayDeleteDB = false
end

--5秒Timer
function ClusterServer:On5SecTimer()
    function Do()
        --删除日志文件
        self:DeleteLogFile()
        
        if self:IsCenterServer( serverId ) then
            return
        end

        --连接断开 或者 未强制断开可以注册
        if not self.isConnectCenterServer and not self.isForceDisconnectCenter then                                                                                                                                                                                                    
            --注册服务器
            self:Reg()
        else
            --向中心服发送ping消息
            if os.time() - self.lastSendPingTime >= 5 then
                self:Ping()
            end

            --向中心服同步服务器信息
            --if os.time() - self.lastSyncServerInfoTime >= self.curClusterConfig.SyncServerInfoTime then
            if os.time() - self.lastSyncServerInfoTime >= 30 then                
                self:SyncServerInfoToCenter()
            end
        end
    end
        
    local isSuc,err = pcall(Do)
    if not isSuc then
        self.isConnectCenterServer = false
        log.info("与上级服务器断开连接,准备重新注册",err)
    end		
end

--接收集群服的消息
function ClusterServer:ClusterRecv( ... )
    local cmd , clusterMsg = ...
    local s2sData = {}
    s2sData.code  = errorInfo.Suc
    s2sData.data = {}

    if 0 == serverId and clusterMsg.serverId == serverId then
        --主服不接收主服发来的消息
        return s2sData
    end

    if not cmd or not clusterMsg then
        s2sData.code  = errorInfo.ErrorCode.ErrRequestParam
        return s2sData
    end

    local serverName  = self:GetServerTypeName( serverId )
    serverName = serverName:gsub("^%u",string.lower)                --将首字母从大写变成小写
    s2sData = skynet.server[ serverName ]:ClusterRecv(...)
    s2sData.desc = errorInfo.ErrorMsg[ s2sData.code ] or "暂无消息提示"
    return s2sData
end

--向主服务器注册
function ClusterServer:Reg()
    local s2sData = {}
    local cfgCluster = skynet.server.common:GetClusterConfig( serverId )
    if not cfgCluster then
        s2sData.code = -1
        return s2sData
    end

	local clusterMsg = {}
	clusterMsg.serverId = serverId
	clusterMsg.serverName = self.serverName.."_"..serverId

    local clusterName = self:GetServerTypeClusterName( serverId )
    local s2sData = self:CallMsgToCenterServer( self.All_Reg , clusterMsg)

	if errorInfo.Suc == s2sData.code then
        self.isConnectCenterServer = true
        self.isForceDisconnectCenter = false
        --同步服务器信息到中心服
        self:SyncServerInfoToCenter()
        log.info(string.format("集群服务器 %s 向中心服注册成功", clusterName))
	else
        log.info(string.format("集群服务器 %s 向中心服注册失败", clusterName))
	end
end

--向主服务器重启
function ClusterServer:Restart()
    local s2sData = {}
    local cfgCluster = skynet.server.common:GetClusterConfig( serverId )
    if not cfgCluster then
        s2sData.code = -1
        return s2sData
    end

	local clusterMsg = {}
	clusterMsg.serverId = serverId
	clusterMsg.serverName = self.serverName.."_"..serverId

    local clusterName = self:GetServerTypeClusterName( serverId )
    local s2sData = self:CallMsgToCenterServer( self.All_Restart , clusterMsg)

	if errorInfo.Suc == s2sData.code then
        log.info(string.format("集群服务器 %s 向中心服重启成功", clusterName))
	else
        log.info(string.format("集群服务器 %s 向中心服重启失败", clusterName))
	end
end

--向主服务器注销
function ClusterServer:UnReg()
    local s2sData = {}
    local cfgCluster = skynet.server.common:GetClusterConfig( serverId )
    if not cfgCluster then
        s2sData.code = -1
        return s2sData
    end

	local clusterMsg = {}
	clusterMsg.serverId = serverId
	clusterMsg.serverName = self.serverName.."_"..serverId

    local clusterName = self:GetServerTypeClusterName( serverId )
    local s2sData = self:CallMsgToCenterServer( self.All_UnReg , clusterMsg)

	if errorInfo.Suc == s2sData.code then
        self.isConnectCenterServer = false
        self.isForceDisconnectCenter = true
        self:SyncServerInfoToCenter()
        log.info(string.format("集群服务器 %s 向中心服注销成功", clusterName))
	else
        log.info(string.format("集群服务器 %s 向中心服注销失败", clusterName))
	end
end

--向主服务器发心跳包
function ClusterServer:Ping()
    self.lastSendPingTime = os.time()

    local clusterMsg = {}
	clusterMsg.serverId = serverId

    local clusterName = self:GetServerTypeClusterName( serverId )
    local s2sData,srcServerName,dstServerName = self:CallMsgToCenterServer( self.All_Ping , clusterMsg)
	if errorInfo.Suc ~= s2sData.code then
        log.info(string.format("集群服务器 %s 向中心服Ping失败", clusterName))
	end
end

--同步服务器信息
function ClusterServer:SyncServerInfoToCenter()
    self.lastSyncServerInfoTime = os.time()

    local c2sData = {}
	c2sData.serverId = serverId
    c2sData.serverInfo = self.serverInfo
    self:SendMsgToCenterServer( self.All_SyncServerInfoToCenter , c2sData)
end

--错误信息发送到中心服
function ClusterServer:SendErrorInfoToCenter( errorCode , errorText )
    local c2sData = {}
	c2sData.serverId = serverId
    c2sData.errorCode = errorCode
    c2sData.errorText = errorText
    self:SendMsgToCenterServer( self.All_ErrorInfo , c2sData)
end

function ClusterServer:GetServerName()
    return self.serverName
end

--是否为中心服务器
function ClusterServer:IsCenterServer( serverId )
    if self.centerServerID == tonumber(serverId) then
        return true
    else
        return false
    end
end

--是否为路由服务器
function ClusterServer:IsRouteServer( serverId )
    if tonumber(serverId) >= self.routeServerMinID and  tonumber(serverId) <= self.routeServerMaxID then
        return true
    else
        return false
    end
end

--是否为多功能服务器
function ClusterServer:IsPayServer( serverId )
    if self.payServerID == tonumber(serverId) then
        return true
    else
        return false
    end
end

--是否为游戏服务器
function ClusterServer:IsGameServer( serverId )
    if tonumber(serverId) >= self.gameServerMinID and  tonumber(serverId) <= self.gameServerMaxID then
        return true
    else
        return false
    end
end

--根据服务器ID获取类型名称
function ClusterServer:GetServerTypeName( serverId )
    serverId = tonumber(serverId)
	for k, v in pairs(skynet.server.gameConfig.ClusterServerConfig) do
        for i = 1, v.groupCount, 1 do
            if serverId == (v.serverId + ( i - 1)) then
                return v.serverName
            end
        end
	end

    log.info("获取集群配置出错",serverId )
    return ""
end

--根据服务器ID获取类型集群名称
function ClusterServer:GetServerTypeClusterName( serverId )
    local serverName = self:GetServerTypeName(serverId)
    return serverName.."_"..serverId
end

--接收同步集群信息
function ClusterServer:RecvSyncClusterInfo( c2sData )
    --这类接收操作必须要按下面方式赋值，否则基类的地址会改变，导致基类无法调用
    self.clusterInfo = {}
    for k, v in pairs( c2sData.clusterInfo ) do
        self.clusterInfo[ k ] = v
    end
end

--接收同步服务器配置
function ClusterServer:RecvSyncServerConfig( c2sData )
    --这类接收操作必须要按下面方式赋值，否则基类的地址会改变，导致基类无法调用
    for k, v in pairs( c2sData.allServerConfig[ "ClusterServer" ] ) do
        self.curClusterConfig[ k ] = v
    end

    --这类接收操作必须要按下面方式赋值，否则基类的地址会改变，导致基类无法调用
    if c2sData.allServerConfig[ skynet.ServerName ] then
        for k, v in pairs( c2sData.allServerConfig[ skynet.ServerName ] ) do
            self.curServerConfig[ k ] = v
        end
    end
    log.info("接收同步服务器配置")
end

--重新注册最新的节点
function ClusterServer:ReloadClusterNode()
    skynet.server.gameConfig:LoadConfig()
    skynet.server.gameConfig:LoadJson()
    log.info("成功载入配置文件 ")

    local clusterList = {}
	local serverName = ""
	for k, v in pairs(skynet.server.gameConfig.ClusterServerConfig) do
		serverName = self:GetServerTypeClusterName( v.serverId )
		clusterList[ serverName ] = string.format("%s:%s",v.internalIp ,v.clusterPort)
	end
	skynet.server.cluster.reload(clusterList)
    log.info("成功载入集群信息 ",skynet.server.common:TableToString(clusterList))
end

--根据登陆和游戏服的ID获取网关服务器ID
function ClusterServer:GetGameServerID( serverId )
    serverId = tonumber(serverId)
    local gameServerId = nil
    if serverId >= self.loginServerMinID and serverId <= self.loginServerMaxID then
        gameServerId = math.floor((serverId % 100) / 2)
        gameServerId = gameServerId + self.gameServerMinID
    elseif serverId >= self.gameServerMinID and serverId <= self.gameServerMaxID then
        gameServerId = math.floor((serverId % 100) / 10)
        gameServerId = gameServerId + self.gameServerMinID
    end
    return gameServerId
end

--发向中心服
function ClusterServer:SendMsgToCenterServer( cmd , msg )
    local centerName = "CenterServer_0"
    skynet.server.cluster.send(centerName,"@"..centerName, "ClusterMsg", cmd , msg or {} )
end

--调用中心服
function ClusterServer:CallMsgToCenterServer( cmd , msg )
    local centerName = "CenterServer_0"
    return skynet.server.cluster.call(centerName,"@"..centerName, "ClusterMsg", cmd , msg or {})
end

--发向指定服务器
function ClusterServer:SendMsgToServerOld( serverId , cmd , msg )
    if self.clusterInfo[ serverId ] then
        local serverName = self:GetServerTypeClusterName( serverId )
        skynet.server.cluster.send(serverName,"@"..serverName, "ClusterMsg", cmd , msg or {})
        return true
    else
        return false
    end
end

--发向指定服务器
function ClusterServer:SendMsgToServer( serverId , cmd , msg )
    function Do( serverId , cmd , msg )
        local serverName = self:GetServerTypeClusterName( serverId )
        skynet.server.cluster.send(serverName,"@"..serverName, "ClusterMsg", cmd , msg or {})
    end
    if self.clusterInfo[ serverId ] then
        pcall( Do , serverId , cmd , msg )
        return true
    else
        return false
    end
end

--调用指定服务器
function ClusterServer:CallMsgToServer( serverId , cmd , msg )
    local isDo,s2cData = false,nil
    function Do( serverId , cmd , msg )
        local serverName = self:GetServerTypeClusterName( serverId )
        return skynet.server.cluster.call(serverName,"@"..serverName, "ClusterMsg", cmd , msg or {} )
    end

    if self.clusterInfo[ serverId ] then
        isDo,s2cData = pcall( Do , serverId , cmd , msg )
        if isDo then
            return s2cData
        else
            return nil
        end
    else
        return nil
    end
end

--除了自己向其它游戏服发送消息
function ClusterServer:SendMsgToAllGameServer( cmd , msg )
    function Do( cmd , msg )
        local minGameId = self.gameServerMinID
        local maxGameId = self.gameServerMaxID
        for k, v in pairs( self.clusterInfo ) do
            if serverId ~= v.serverId and v.serverId >= minGameId and v.serverId <= maxGameId and self.Status_Running == v.status then
                self:SendMsgToServer( v.serverId , cmd, msg )
            end
        end 
    end

    pcall( Do , cmd , msg )
end

--删除过期日志文件
function ClusterServer:DeleteLogFile()
    function Do()
        local nowTime = os.time()

        --凌晨3点删除3天前的日志
        if 3 == os.date("*t", nowTime).hour and not self.isTodayDeleteLog then
            self.isTodayDeleteLog = true
            log.info("开始删除文件夹")
            local nowTime = os.time()
            local delTime=os.time({year=os.date("*t", nowTime).year, month=os.date("*t", nowTime).month, day=os.date("*t", nowTime).day - self.curClusterConfig.DeleteLogDayNum})
            local path = string.format("rm -rf log/Server_%d/%d-%d-%d",serverId,os.date("*t", delTime).year ,os.date("*t", delTime).month,os.date("*t", delTime).day)
            os.execute(path)
            log.info("删除文件"..path)
            log.info("结束删除文件夹")
        end

        --主服才执行
        if 4 == os.date("*t", nowTime).hour and not self.isTodayDeleteDB then
            self.isTodayDeleteDB = true
        end
    end

    local isSuc,err = pcall(Do)
    if not isSuc then
        log.info("删除过期文件内部错误 DeleteLogFile",err)
    end		

end

skynet.server.clusterServer= ClusterServer
return ClusterServer