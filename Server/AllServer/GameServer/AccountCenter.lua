local skynet = require "skynet"
local oo = require "Class"
local json =require "json"
local log = require "Log"
local sqlUrl = require "SqlUrl"
local playerFields = require "PlayerFields"
local errorInfo = require "ErrorInfo"
local serverId = tonumber(skynet.getenv "serverId")
local redisKeyUrl = require "RedisKeyUrl"
local dbData = require "DBData"
local player = require "Player"
local dataType = require "DataType"
local queue = require "Queue"
require "TableUtility"

local AccountCenter = oo.class()
AccountCenter.Platform_local = "Local"
AccountCenter.Platform_WeChat = "WeChat"
AccountCenter.PerSaveMaxCount = 200             --每次保存最多个数

--初始化
function AccountCenter:Init()
    --初始化默认DB索引(千成不能删除，非常重要 开始)！！！！！！！！！！！！！！！
    
    local key = nil
    for i = 1, skynet.server.gameConfig.DBInfoConfig.playerTableCount, 1 do
        key = string.format(redisKeyUrl.AccountServerUserDBID , i )
        if not skynet.server.redis:exists( key) then
            skynet.server.redis:set( key , 10000000 * i )
        end
    end

    --设置游戏服的版本号
    if not skynet.server.redis:exists( key)  then
        skynet.server.redis:set( redisKeyUrl.GameServerVersion , 1 )
    end
    
    
    --！！！！！！！！！！！！重要结束！！！！！！！！！！！！！！！！！！！！！
    
    self.queueAccount = {}
    for i = 1, skynet.server.gameConfig.DBInfoConfig.playerTableCount, 1 do
        self.queueAccount[ i ] = queue.new()
    end
end

--跨天
function AccountCenter:OnNewDay()

end

--1秒Timer
function AccountCenter:On1SecTimer()
    if not self:IsAccountCenter( serverId ) then
        return
    end
end

--5秒Timer
function AccountCenter:On5SecTimer()
    local t0 = skynet.GetTime()
    --self:SaveCacheCreateAccountToDB()
    local t1 = skynet.GetTime()
    self:CheckOfflineUser()
    local t2 = skynet.GetTime()
    self:IntervalSaveUser()
    local t3 = skynet.GetTime()
    log.info("AccountCenter:On5SecTimer " , t1 - t0  , t2 - t1 , t3 - t2 )
end

--间隔保存用户信息
function AccountCenter:IntervalSaveUser()
    function Do()
        local playerList = skynet.server.playerCenter:GetPlayerList()
        local saveCount = 0
        local saveUser = ""
        local saveUserMaxTime = skynet.server.gameServer.curServerConfig.IntervalSaveUserMaxTime 
        local saveUserMaxCount = skynet.server.gameServer.curServerConfig.IntervalSaveUserMaxCount 

        for userId, value in pairs( playerList ) do
            if saveCount >= saveUserMaxCount  then                    --一次保存200个
                break
            end
            local dbIndex = value.player.basicInfo.dbIndex
            local account = value.player.basicInfo.accountName

            if skynet.server.playerCenter.Status_Playing == value.status and                --游戏进行中
                    not self.queueAccount[ dbIndex ]:IsExist( account ) and                      --并且未在创建缓存中
                    skynet.GetTime() - value.lastIntervalSaveTime >= saveUserMaxTime and                 --时间超过十分钟
                    self:SavePlayerToDB( value.player , true ) then                                     --才进行间隔保存
                
                saveCount = saveCount +1
                value.lastIntervalSaveTime = skynet.GetTime()
            end
        end
        log.info(string.format("间隔保存数量 %d" , saveCount ))
        return true
    end

    local ret,err = pcall(Do)
    if not ret or not err then
        log.info("内部错误信息 IntervalSaveUser 保存当前玩家失败" ,ret ,err )
        return false
    end

    return true
end

--检查玩家是否超时未游戏
function AccountCenter:CheckOfflineUser()
    function Do()
        local playerList = skynet.server.playerCenter:GetPlayerList()
        local saveCount = 0
        local offlineCount = 0
        local curTime = skynet.GetTime()

        local checkPingTimeout = skynet.server.gameServer.curServerConfig.CheckPingTimeout
        local checkOfflineUserTime = skynet.server.gameServer.curServerConfig.CheckOfflineUserTime

        --如果服务器停止了，就尽快让玩家数据落地
        local clusterInfo = skynet.server.gameServer.clusterInfo
        if clusterInfo and clusterInfo[ serverId ] and clusterInfo[ serverId ].status and clusterInfo[ serverId ].status == skynet.server.gameServer.Status_Stop then
            checkPingTimeout = 60
            checkOfflineUserTime = 90
        end

        for userId, value in pairs( playerList ) do
            local dbIndex = value.player.basicInfo.dbIndex
            local account = value.player.basicInfo.accountName

            if not self.queueAccount[ dbIndex ]:IsExist( account ) then                  
                --玩家未在创建缓存中，才进行保存操作

                --玩家ping超时，就设为掉线状态
                if 0 == skynet.AddTime and 
                        skynet.server.playerCenter.Status_Playing == value.status and 
                        curTime - value.pingTime >= checkPingTimeout then

                    log.info(string.format("玩家 %d netType %d Ping超时 %d 秒 强制让玩家掉线 " , userId , value.netType , curTime - value.pingTime))
                    local netType, socketId, agentId = value.netType, value.socketId, value.agentId
                    if skynet.server.playerCenter:UserOffline(userId, netType, socketId) then
                        skynet.server.playerCenter:CloseSocket(netType, socketId, agentId)
                        offlineCount = offlineCount + 1
                    end
                end

                --玩家掉线超过指定时间，就进行数据落地
                if saveCount < self.PerSaveMaxCount  and 
                        skynet.server.playerCenter.Status_Offline == value.status and            --离线状态
                        0 ~= value.offlineTime and 
                        curTime - value.offlineTime >= checkOfflineUserTime then           --离线时间超过一定值

                    log.info("玩家" ,userId, "超时未游戏，已被服务器下线")
                    if self:SavePlayerToDB( value.player , false ) then
                        saveCount = saveCount +1
                    end
                end
            end
        end

        log.info(string.format("下线数量 %d 落地保存数量 %d" , offlineCount , saveCount ))
        return true
    end

    local ret,err = pcall(Do)
    if not ret or not err then
        --保存玩家数据报错了，有可能是数据有问题，无法转成json，所以直接打到文件中,方便查看
        log.info("内部错误信息 CheckOfflineUser 保存当前玩家失败"  ,ret ,err)
        return false
    end
    
    return true
end

--用户登陆游戏
function AccountCenter:UserLoginGame( c2sData , s2cData )
    local platform = c2sData.data.platform
    local account = c2sData.data.loginAccount
    --local t1 = skynet.GetTime()

    --检查是创建还是登陆
    local redisKey = string.format(redisKeyUrl.AccountServerUserList , account )
    if not skynet.server.redis:exists( redisKey) then
        --不存在帐号，创建帐号
        self:UserCreateToDB( c2sData , s2cData )
    else
        --这里肯定是存在玩家帐号的
        local dbIndex = skynet.server.redis:hget( redisKey , "DBIndex")
        local userId = tonumber(skynet.server.redis:hget( redisKey , "UserID"))     --从REDIS中取出来的数据会变成字符串
        log.info("玩家登陆游戏" , dbIndex , userId , platform ,  account )

        --根据玩家是否在线来决定从哪里去取数据
        local isExistOnlinePlayer = skynet.server.playerCenter:IsExistPlayer( account )
        if isExistOnlinePlayer then
            --直接从内存中加载数据
            self:LoadUserFromMem( account , userId , s2cData )
        else
            --玩家数据不在内存中，从DB中加载
            self:LoadUserFromDB( c2sData , s2cData , dbIndex , userId )
        end

        --更新下登陆IP地址
        s2cData.data.playerData.basicInfo.lastLoginIP = c2sData.addr
    end

    if errorInfo.Suc == s2cData.code then
        --将该玩家的ID放入在线玩家列表中
        redisKey = string.format( redisKeyUrl.RouteServerLoginInfoHash , account )
        skynet.server.redis:hset( redisKey , "Status" , dataType.LoginStatus_IntoGame )          --修改登录状态
        skynet.server.redis:persist( redisKey )                                                                             --不删除玩家的登录信息

        --table.logAll(s2cData.data.playerData)

        s2cData.data.playerData = json:encode(s2cData.data.playerData)
        log.info("将玩家UserID 加入到在线列表成功 ",account )
    else
        log.info("将玩家UserID 加入到在线列表失败  ",account , s2cData.code)
    end
end

--创建用户数据到DB中
function AccountCenter:UserCreateToDB( c2sData , s2cData )
    local platform = c2sData.data.platform
    local account = c2sData.data.loginAccount
    local version = c2sData.data.version
    local configType = c2sData.data.configType
    local mobile = c2sData.data.mobile

    s2cData.code = errorInfo.Suc
    s2cData.data = {}

    --检查服务器是否能注册
    if not skynet.server.gameServer.curServerConfig.IsCanReg then
        s2cData.code = errorInfo.ErrorCode.ForbidUserReg
        return s2cData
    end

    local rand = 0
    local token = ""
    local sql = nil
    local queryData = nil
    local curId = nil

    --分配DB索引
    local redisKey = string.format(redisKeyUrl.AccountServerCurDBIndex )
    local dbIndex = skynet.server.redis:incr(redisKey)

    if dbIndex > skynet.server.gameConfig.DBInfoConfig.playerTableCount then
        skynet.server.redis:set(redisKey , 1)
        dbIndex = 1
    end

    --获取最新DBID
    redisKey = string.format(redisKeyUrl.AccountServerUserDBID , dbIndex )
    local curId = skynet.server.redis:incr(redisKey)

    --所有玩家列表到redis
    local keyUserList = string.format(redisKeyUrl.AccountServerUserList  , account )
    skynet.server.redis:hset( keyUserList , "DBIndex" ,dbIndex )
    skynet.server.redis:hset( keyUserList , "UserID" ,curId )

    local cacheCount = 0
    local cacheAccountInfo = {}                 --缓存帐号信息

    if 0 == cacheCount then
        --所有玩家列表到DB
        sql = string.format(sqlUrl.insertUserDBIndexToUser  , curId , platform ,  account , dbIndex )
        queryData = skynet.server.db:Query( "account" , sql )
        if 1 ~= queryData.affected_rows then
            log.info("插入DBIndex失败",skynet.server.common:TableToString(queryData) ,sql)
            s2cData.code = errorInfo.ErrorCode.AlreadyCreateAccount
            log.info("创建user数据失败，删除redis中的key ",keyUserList)
            skynet.server.redis:del(keyUserList)
            return s2cData
        end
    else
        --将创建的帐号信息进入队列
        cacheAccountInfo.curId = curId
        cacheAccountInfo.platform = platform
    end

    --组装玩家的游戏数据
    local newPlayer = {}
    newPlayer.basicInfo = {}
    dbData:Traversal( newPlayer.basicInfo , playerFields.InitBasicInfo )
    newPlayer.basicInfo.dbIndex = dbIndex
    newPlayer.basicInfo.userID = tonumber(curId)
    newPlayer.basicInfo.platform = platform
    newPlayer.basicInfo.accountName = account
    newPlayer.basicInfo.appVersion = c2sData.data.version
    newPlayer.basicInfo.channel = c2sData.data.channel
    newPlayer.basicInfo.regTime = skynet.GetTime()
    newPlayer.basicInfo.regIP = c2sData.addr
    newPlayer.basicInfo.lastLoginIP = c2sData.addr
    newPlayer.basicInfo.lastExitTime = 0
    newPlayer.basicInfo.mobile = mobile

    --根据XX来定配置
    newPlayer.basicInfo.configType = skynet.server.gameConfig:GetConfigType( configType , 1 ) 
    
    --游戏数据
    newPlayer.gameData = {}

     --非存档用户可以初始化线上数据
    dbData:Traversal( newPlayer.gameData , playerFields.InitGameData )

    --在player表中创建玩家的数据
    if 0 == cacheCount then
        sql = string.format(sqlUrl.insertAccountToPlayer  ,curId , account , platform ,  json:encode( newPlayer.basicInfo ) , json:encode( newPlayer.gameData ))
        queryData = skynet.server.db:QueryPlayer( dbIndex , sql )
        if 1 ~= queryData.affected_rows then
            log.info("未成功创建用户ID信息 ",account)
            log.info("失败SQL ",sql)
            log.info("创建player数据失败，删除user中的玩家ID",curId)
            sql = string.format(sqlUrl.deleteUserDBIndexToUser ,  curId)
            skynet.server.db:Query( "account" , sql )
            log.info("创建player数据失败，删除redis中的key",keyUserList)
            skynet.server.redis:del(keyUserList)
            s2cData.code = errorInfo.ErrorCode.AlreadyCreateAccount
            return s2cData
        end       
    else
        cacheAccountInfo.basicInfo = newPlayer.basicInfo
        cacheAccountInfo.gameData = newPlayer.gameData
        self.queueAccount[ dbIndex ]:EnQueue( account , cacheAccountInfo )
    end

    --创建后再进入游戏
    log.info("创建帐号并登陆成功 用户ID",curId,account )

    local userData = {}
    userData.userId = curId
    userData.account = account
    userData.playerData = newPlayer
    userData.announce = ""
    s2cData.data = userData
end

--从内存中加载玩家数据
function AccountCenter:LoadUserFromMem( account , userId , s2cData )
    local player = skynet.server.playerCenter:GetPlayer( userId )
    if not player then
        log.info(string.format("玩家 %d  从内存中加载失败",userId ))
        s2cData.code = errorInfo.ErrorCode.NoExistUser
        return
    end

    local playerData = {}
    playerData.basicInfo = player.basicInfo
    playerData.gameData = player.gameData

    --用户数据
    local userData = {}
    userData.userId = userId
    userData.account = account
    userData.playerData = playerData
    userData.announce = ""
    s2cData.data = userData
    log.info(string.format("玩家 %d 从内存中加载数据",userId))
end

--从DB中加载玩家数据
function AccountCenter:LoadUserFromDB( c2sData , s2cData , dbIndex , userId )
    local platform = c2sData.data.platform
    local account = c2sData.data.loginAccount

    --从玩家表中获取数据
    local sql = string.format(sqlUrl.queryAccountFromPlayer , userId )
    log.debug(sql)
    local queryData = skynet.server.db:QueryPlayer( dbIndex , sql )
    queryData = queryData[1]

    local basicInfo =  json:decode(queryData.BasicInfo)
    local gameData =  json:decode(queryData.GameData)

    --检查是否有新字段,有新字段进行处理
    dbData:CheckNewFields( basicInfo , playerFields.InitBasicInfo)
    dbData:CheckNewFields( gameData , playerFields.InitGameData)

    local playerData = {}
    playerData.basicInfo = basicInfo
    playerData.gameData = gameData

    --用户数据
    local userData = {}
    userData.userId = userId
    userData.account = account
    userData.playerData = playerData
    userData.announce = ""
    s2cData.data = userData
    log.info(string.format("玩家 %d  从DB中加载数据",userId))
end

--同步玩家数据到Redis
function AccountCenter:SyncPlayerDataToRedis( playerData , redisKey )
    local basickey = ""
    if not redisKey then
        basickey = string.format(redisKeyUrl.AccountServerOnlinePlayer  , playerData.basicInfo.platform , playerData.basicInfo.userID )
    else
        basickey = string.format("%s" , redisKey)
    end

    for k, v in pairs( playerData ) do
        if "table" == type( v ) then
            self:SyncPlayerDataToRedis(  v , string.format("%s:%s" , basickey , k ))
        else
            skynet.server.redis:hset(basickey,k,v)
        end
    end
end

--从Redis获取玩家数据
function AccountCenter:GetPlayerFromRedis( id  , redisKeyUrl , initData ,data )
    if -1 == id then
        return
    end
    for k, v in pairs( initData ) do
        if "table" == type(v[2]) then
            redisKeyUrl = string.format("%s:%s" , redisKeyUrl , v[1] )
            data[ v[1] ] = {}
            self:GetPlayerFromRedis( id , redisKeyUrl , v[2] , data[ v[1] ] )
        else
            data[ v[1] ] = skynet.server.redis:hget(redisKeyUrl, v[1] )
        end
    end
end

--从Redis中删除玩家数据
function AccountCenter:DeletePlayerDataFromRedis( userId , redisKeyUrl , initData )
    for k, v in pairs( initData ) do
        if "table" == type(v[2]) then
            redisKeyUrl = string.format("%s:%s" , redisKeyUrl , v[1] )
            self:DeletePlayerDataFromRedis( userId , redisKeyUrl , v[2] )
        else
            local fields = skynet.server.redis:hkeys(redisKeyUrl)
            for k, v in pairs(fields) do
                skynet.server.redis:hdel(redisKeyUrl , v)
            end
        end
    end
end

--保存玩家数据到DB isIntervalSave非间隔保存
function AccountCenter:SavePlayerToDB( player , isIntervalSave )
    function Do()
        local platform = player.basicInfo.platform
        local account = player.basicInfo.accountName
        local userId = player.basicInfo.userID

        local basicInfo = player.basicInfo
        local gameData = player.gameData

        --计算在线时间
        if not isIntervalSave then
            local gameTime = skynet.GetTime() - player.tmpData.intoTime
            basicInfo.allGameTime = basicInfo.allGameTime + gameTime
        end

        --获取数据库索引
        local redisKey = string.format(redisKeyUrl.AccountServerUserList , account )
        local dbIndex = skynet.server.redis:hget( redisKey , "DBIndex")

        --更新玩家所有数据到数据库
        local sql = string.format(sqlUrl.saveAccountToPlayer , json:encode(basicInfo) , json:encode(gameData) , userId )
        local queryData = skynet.server.db:QueryPlayer( dbIndex , sql )
        if not queryData then
            log.info(string.format("玩家 %d 未成功保存数据到DB 数据库索引 %d ", userId , dbIndex ))
            return false
        else
            log.info(string.format("玩家 %d 成功保存数据到DB 数据库索引 %d ", userId , dbIndex ))
        end

        --不是间隔保存才会剔除玩家
        if not isIntervalSave then
            --让玩家从在线列表中删除
            redisKey = string.format( redisKeyUrl.RouteServerLoginInfoHash  , account )
            skynet.server.redis:del( redisKey )
            skynet.server.playerCenter:UserExit( userId )
            --log.info(string.format("玩家 %d 落地打印 数据库索引 %d Sql %s", userId , dbIndex , sql))
        end
        return true
    end

    local ret,err = pcall(Do)
    if not ret or not err then
        log.info("内部错误信息 保存当前玩家失败",player.basicInfo.userID ,ret ,err , skynet.server.common:TableToString(player.gameData))
        return false
    end

    return true
end

--检查参数是否有效
function AccountCenter:CheckParam( key , value)
    if nil == key or nil == value then
        return false
    end

    local suc = true
    local paramLen = 0         --参数长度，字符串会取长度，其余参数为0
    if "string" == type(value) then
        paramLen = #value
    end
    
    if "platform" == key and paramLen > 32 then
        suc = false
    elseif "loginAccount" == key and paramLen > 40 then        
        suc = false 
    elseif "loginToken" == key and 8 ~= paramLen then     
        suc = false 
    elseif "hardwareCode" == key and paramLen > 64 then        
        suc = false 
    elseif "channel" == key and paramLen > 32 then        
        suc = false 
    elseif "gameCgi" == key and paramLen > 32 then        
        suc = false 
    elseif "configType" == key and ( paramLen > 16 or nil == skynet.server.gameConfig:GetConfigType( value , 1 ) ) then        
        suc = false 
    end

    if not suc then
        log.warning(string.format("参数 %s 值 %s 异常 长度 %d" , key , value, paramLen ))
    end

    return suc
end

--保存缓存账号到DB（废弃）
function AccountCenter:SaveCacheCreateAccountToDB()
    local userPararm = nil
    local playerPararm = nil

    local cacheCount = skynet.server.gameServer.curServerConfig.PerSaveCacheCreateAccount or 0
    cacheCount = 0
    if 0 == cacheCount then
        return false
    end

    for dbIndex = 1, skynet.server.gameConfig.DBInfoConfig.playerTableCount, 1 do
        local sqlUser = sqlUrl.insertUserDBIndexToUser1
        local sqlPlayer = sqlUrl.insertAccountToPlayer1
        local saveCount = 0                                     --当前保存的数量
        local account = nil
        local accountInfo = nil
        local queueCount = self.queueAccount[ dbIndex ].Count                   --当前队列中的缓存数量
        local curSaveList = {}
        log.info(string.format("目前缓存账号信息 DB %d 数量 %d" , dbIndex , queueCount ))

        function Do()
            for i = 1, queueCount , 1 do
                --从队列中取出数据
                local item = self.queueAccount[ dbIndex ]:DeQueue()
                if not item or not item.key or "" == item.key or not item.value then
                    break
                end

                account = item.key
                accountInfo = item.value
                saveCount = saveCount + 1
                table.insert( curSaveList  , account )

                --组装SQL
                userPararm =  string.format(sqlUrl.insertUserDBIndexToUser2 , accountInfo.curId , accountInfo.platform , account , dbIndex )
                sqlUser = sqlUser .. userPararm

                playerPararm =  string.format(sqlUrl.insertAccountToPlayer2 , accountInfo.curId  , account , accountInfo.platform , json:encode( accountInfo.basicInfo ) , json:encode( accountInfo.gameData ) )
                sqlPlayer = sqlPlayer .. playerPararm

                if saveCount >= cacheCount  then
                    break
                end   
            end
 
            if saveCount >0 then
                --超过最大保存次数
                local curTime = skynet.GetTime()
                sqlUser = string.sub(sqlUser , 1, -2 )    --去掉最后一个逗号
                local queryData = skynet.server.db:Query( "account" , sqlUser )
                if saveCount ~= queryData.affected_rows then
                    log.info("user 插入数据失败", sqlUser , skynet.server.common:TableToString(queryData))
                    skynet.server.clusterServer:SendErrorInfoToCenter( errorInfo.ErrorCode.CacheCreateAccountError , string.format("user 插入数据失败 %d %d", saveCount or 0 , queryData.affected_rows or 0 ))
                end
                log.info(string.format("user 保存缓存创建玩家数据 数据库索引 %d 应保存人数 %d 实际保存人数 %d 保存用时 %d 秒", dbIndex , saveCount , queryData.affected_rows , curTime - skynet.GetTime()))
    
                sqlPlayer = string.sub(sqlPlayer , 1, -2 )    --去掉最后一个逗号
                queryData = skynet.server.db:QueryPlayer( dbIndex , sqlPlayer )
                if saveCount ~= queryData.affected_rows then
                    log.info("player 插入数据失败", sqlUser , skynet.server.common:TableToString(queryData))
                    skynet.server.clusterServer:SendErrorInfoToCenter( errorInfo.ErrorCode.CacheCreateAccountError , string.format("player 插入数据失败 %d %d", saveCount or 0 , queryData.affected_rows or 0 ))
                end
                log.info(string.format("player 保存缓存创建玩家数据 数据库索引 %d 应保存人数 %d 实际保存人数 %d 保存用时 %d 秒", dbIndex , saveCount , queryData.affected_rows , curTime - skynet.GetTime() ))
            end
        end

        local ret,err = pcall(Do)
        if not ret then
            log.info("内部错误信息 缓存保存当前玩家失败1", ret ,err , account , sqlUser , sqlPlayer)
            log.info("内部错误信息 缓存保存当前玩家失败2", skynet.server.common:TableToString(curSaveList))
            return
        end
    end
    return true
end

skynet.server.accountCenter = AccountCenter
return AccountCenter
