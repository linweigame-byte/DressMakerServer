local RedisKeyUrl ={}

RedisKeyUrl.accountMailList = "AccountMailListHash:%s"

--中心服

--路由服
RedisKeyUrl.RouteServerLoginInfoHash = "RouteServer:LoginInfoHash:%s"                 --登录信息 参数 帐号
RedisKeyUrl.RouteWhiteList = "RouteServer:WhiteList"                                  --白名单 HashMap[账号]-[备注]
RedisKeyUrl.RouteBlackList = "RouteServer:BlackList"                                                    --黑名单[Set]

--监控服
RedisKeyUrl.MonitorServerIPBlackListZSet = "MonitorServer:IPBlackListZSet"                --IP黑名单

--多功能服
RedisKeyUrl.MultiServerActivityID = "MultiServer:Activity:ID"                 --最新活动ID

--支付服
RedisKeyUrl.PayServerPayFailedAccountSet = "PayServer:PayFailedAccountSet"                      --充值失败的玩家集合
RedisKeyUrl.PayServerPayFailedAccountList = "PayServer:PayFailedAccountList:%s"                 --充值失败的玩家目前有多少失败的数据 参数 帐号
RedisKeyUrl.PayServerAllPlayerPayAccountZSet = "PayServer:AllPlayerPayAccountZSet"                      --每个玩家充值的金额总和

--官网充值需要key
RedisKeyUrl.PayServerOfficialPayFailedAccountSet = "PayServer:OfficialPayFailedAccountSet"                      --充值失败的玩家集合
RedisKeyUrl.PayServerOfficialPayFailedAccountList = "PayServer:OfficialPayFailedAccountList:%s"                 --充值失败的玩家目前有多少失败的数据 参数 帐号

--帐号服
RedisKeyUrl.AccountServerUserDBID = "AccountServer:DBInfor:UserDBID:%d"                     --用户DBID 参数 DBIndex
RedisKeyUrl.AccountServerCurDBIndex = "AccountServer:DBInfor:CurDBIndex"                    --当前DB索引
RedisKeyUrl.AccountServerUserList = "AccountServer:DBInfor:UserList:%s"                      --所有玩家列表 参数 账号
RedisKeyUrl.AccountServerOnlinePlayer = "AccountServer:OnlinePlayer:%s:%d"                    --当前数据库中player数据 参数 平台 UserID
RedisKeyUrl.AccountServerOldPlayer = "AccountServer:OldPlayer"              --所有已处理过的用户的id  Set[uid]

--游戏服
RedisKeyUrl.GameServerVersion = "GameServer:Version"            --版本号
RedisKeyUrl.GameServerMailTemplateID = "GameServer:MailTemplate:ID"                 --邮件模板ID
RedisKeyUrl.GameServerMailListID = "GameServer:MailList:ID"                 --邮件列表ID
RedisKeyUrl.GameServerMsgMail = "GameServer:MsgMail:%s"                         --私信邮件（玩家账号） List[mailJson]
RedisKeyUrl.GameServerPersonalDetail = "GameServer:Personal:Detail:%s"   --我的个人详情 参数 我的partnerId
RedisKeyUrl.GameServerPlayerInfolastExitTime = "GameServer:PlayerInfo:lastExitTime"       --玩家上一次退出时间
RedisKeyUrl.GameServerPlayerInfolastLoginTime = "GameServer:PlayerInfo:lastLoginTime"       --玩家上一次登录时间


--第三方订阅
RedisKeyUrl.ThirdSubscribe = "ThirdSubscribe:%s"
RedisKeyUrl.ThirdSubscribeKeyAll = "ThirdSubscribe:*"

--将Redis数据返回顺序表
function RedisKeyUrl:CovertOrderTable( redisData )
    local data = {}
    local key = ""
    local value = ""
    for k, v in pairs( redisData ) do
        if 1 == k % 2 then
            key = v
        end

        if 1 ~= k % 2 then
            value = tonumber(v)
            table.insert( data , { key = key ,  value = value })
        end
    end 
    return data
end

--将Redis数据按原生数据类型返回
function RedisKeyUrl:CovertTableOriginal(redisData)
    local data = {}
    local key = ""
    local value = ""
    for k, v in pairs( redisData ) do
        if 1 == k % 2 then
            key = v
        end

        if 1 ~= k % 2 then
            value = v
            table.insert( data , { key = key ,  value = value })
        end
    end 
    return data
end

--将Redis数据返回成表
function RedisKeyUrl:CovertTable( redisData )
    local data = {}
    local keyField = ""
    local count = 0
    for k, v in pairs( redisData ) do
        if 1 == k % 2 then
            keyField = v
        else
            if "true" == v then
                data[ keyField ] = true
            elseif "false" == v then
                data[ keyField ] = false
            elseif nil == tonumber(v) then
                data[ keyField ] = v
            else
                data[ keyField ] = tonumber(v)      --从redis中取出数据能转成整型就转成整型
            end
            count = count + 1
        end
    end 
    return data,count
end

--将Redis数据返回数据进行转换
function RedisKeyUrl:CovertValue( value )
    if "true" == value then
        return true
    elseif "false" == value then
        return false
    elseif nil ~= tonumber(value) then
        return tonumber(value)      --从redis中取出数据能转成整型就转成整型
    else
        return value
    end
end

return RedisKeyUrl