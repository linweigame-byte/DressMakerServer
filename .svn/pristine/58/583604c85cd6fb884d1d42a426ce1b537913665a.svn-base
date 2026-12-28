local skynet = require "skynet"
local oo = require "Class"
local log = require "Log"
local pb = require "pb"
local dataType = require "DataType"
local errorInfo = require "ErrorInfo"
local redisKeyUrl = require "RedisKeyUrl"
local json =require "json"
local serverId = tonumber(skynet.getenv "serverId")
local Personal = oo.class()

Personal.MaxClothesType = 8         --最大服饰类型
Personal.MaxColorType = 3             --最大颜色类型
Personal.MaxNickNameLen = 21    --最大昵称长度

Personal.AddGoods = 1           --添加物品
Personal.DelGoods = 2           --移除物品

--初始数据
function Personal:InitData( player )
    local redisKey = string.format( redisKeyUrl.GameServerPersonalDetail , player.userId )   
    --不存在的玩家ID，设置到玩家数据中
    skynet.server.redis:hmset( redisKey , 
    "dbIndex" , player.basicInfo.dbIndex ,
    "platform" , player.basicInfo.platform ,
    "account" , player.basicInfo.accountName ,
    "userId" , player.userId,
    "updateTime" , skynet.GetTime())
end

--获取个人详情
function Personal:GetDetail( userId )
    local redisKey = string.format( redisKeyUrl.GameServerPersonalDetail , userId )   
    if not skynet.server.redis:exists( redisKey) then
        return nil
    end

    local basicInfo = skynet.server.redis:hgetall(redisKey)
    basicInfo = redisKeyUrl:CovertTable(basicInfo)
    return basicInfo
end

--获取个人多个参数详情( 该接口需要测试下)
function Personal:GetMulDetail( userId , ... )
    local redisKey = string.format( redisKeyUrl.GameServerPersonalDetail , userId )   
    if not skynet.server.redis:exists( redisKey) then
        return nil
    end

    local value = skynet.server.redis:hmget(redisKey , ...)
    value = redisKeyUrl:CovertTable(value)
    return value
end

--获取个人单个参数详情
function Personal:GetCurDetail( userId , keyName )
    local redisKey = string.format( redisKeyUrl.GameServerPersonalDetail , userId )   
    if not skynet.server.redis:exists( redisKey) then
        return nil
    end

    local value = skynet.server.redis:hget(redisKey , keyName)
    return redisKeyUrl:CovertValue( value )
end

--设置个人详情
function Personal:SetDetail( userId , ...  )
    local redisKey = string.format( redisKeyUrl.GameServerPersonalDetail , userId )   
    if skynet.server.redis:exists( redisKey ) then
        skynet.server.redis:hmset( redisKey ,  "updateTime" , skynet.GetTime() , ... )
    end
end

--个人详情累加(整型数据才能操作)
function Personal:AccDetail( userId , key , value  )
    local redisKey = string.format( redisKeyUrl.GameServerPersonalDetail , userId )   
    if skynet.server.redis:exists( redisKey ) then
        skynet.server.redis:hincrby( redisKey ,  key , tonumber(value) )
        skynet.server.redis:hset( redisKey ,  "updateTime" , skynet.GetTime())
    end
end

--删除个人详情
function Personal:DeleteDetail( partnerId , ...  )
    local redisKey = string.format( redisKeyUrl.GameServerPersonalDetail , partnerId )   
    if skynet.server.redis:exists( redisKey ) then
        skynet.server.redis:hdel( redisKey ,  ... )
    end
end

--获取信息
function Personal:GetInfo( player )
    local data = {}
    data.nickName = player.gameData.nickName
    data.clothesData = player.gameData.personal.clothesData
    data.colorData = player.gameData.personal.colorData
    return data
end

--增加拥有的各种信息
function Personal:AddOwnData( player , ownType , ownIds , newOwn )
    local curData = player.gameData.personal
    if nil == ownIds then
        return
    end

    if "table" == type( ownIds ) then
        --如果传进来是个表，就遍历
        for k, v in pairs( ownIds ) do
            --头衔需要根据ID获取下类型
            if dataType.PersonalOwnType_Title1 == ownType or dataType.PersonalOwnType_Title2 == ownType then
                ownType = self:GetTitleOwnType( player , v )
            end

            if ownType == dataType.PersonalOwnType_Head then
                self:ChangeGainInfo(player , dataType.GoodsType_HeadAndHeadFrame , v , dataType.HeadType_Head , skynet.server.personal.AddGoods)
            elseif ownType == dataType.PersonalOwnType_HeadFrame then
                self:ChangeGainInfo(player , dataType.GoodsType_HeadAndHeadFrame , v , dataType.HeadType_Frame , skynet.server.personal.AddGoods)
            elseif ownType == dataType.PersonalOwnType_Title1 then
                table.insert( curData.ownTitle1s , v )
            elseif ownType == dataType.PersonalOwnType_Title2 then
                table.insert( curData.ownTitle2s , v )
            elseif ownType == dataType.PersonalOwnType_Medal then
                table.insert( curData.ownMedals , v )
            end
            table.insert( newOwn , { ownType = ownType , ownId = v })
        end
    else
        if 0 == ownIds then
            return
        end

        if dataType.PersonalOwnType_Title1 == ownType or dataType.PersonalOwnType_Title2 == ownType then
            ownType = self:GetTitleOwnType( player , ownIds )
        end

        if ownType == dataType.PersonalOwnType_Head then
            self:ChangeGainInfo(player , dataType.GoodsType_HeadAndHeadFrame , ownIds , dataType.HeadType_Head , skynet.server.personal.AddGoods)
        elseif ownType == dataType.PersonalOwnType_HeadFrame then
            self:ChangeGainInfo(player , dataType.GoodsType_HeadAndHeadFrame , ownIds , dataType.HeadType_Frame , skynet.server.personal.AddGoods)
        elseif ownType == dataType.PersonalOwnType_Title1 then
            table.insert( curData.ownTitle1s , ownIds )
        elseif ownType == dataType.PersonalOwnType_Title2 then
            table.insert( curData.ownTitle2s , ownIds )
        elseif ownType == dataType.PersonalOwnType_Medal then
            table.insert( curData.ownMedals , ownIds )
        end
        table.insert( newOwn , { ownType = ownType , ownId = ownIds })
    end
end

--是否存在该玩家
function Personal:IsExist( partnerId )
    local redisKey = string.format( redisKeyUrl.GameServerPersonalDetail , partnerId )   
    if not skynet.server.redis:exists( redisKey) then
        return false
    end
    return true
end

--更新个人获取物品信息
function Personal:ChangeGainInfo( player , goodsType , goodsId , type , status )
    if status == self.AddGoods then
        --先添加对应物品
        if type == dataType.HeadType_Head then
            table.insert(player.gameData.personal.ownHeadIds , goodsId)
        elseif type == dataType.HeadType_Frame then
            table.insert(player.gameData.personal.ownHeadFrameIds , goodsId)
        end
        --再更新对应记录
        table.insert(player.gameData.personal.gainGoodsInfo , {type = goodsType , id = goodsId , count = 1 , gainTime = skynet.GetTime()})
    elseif status == self.DelGoods then
        --先移除对应物品
        if type == dataType.HeadType_Head then
            for k ,v in pairs(player.gameData.personal.ownHeadIds) do
                if v == goodsId then
                    table.remove(player.gameData.personal.ownHeadIds , k)
                    break
                end
            end
        elseif type == dataType.HeadType_Frame then
            for k ,v in pairs(player.gameData.personal.ownHeadFrameIds) do
                if v == goodsId then
                    table.remove(player.gameData.personal.ownHeadFrameIds , k)
                    break
                end
            end
        end
        --再移除对应记录
        for k ,v in pairs(player.gameData.personal.gainGoodsInfo) do
            if v.type == goodsType and v.id == goodsId then
                table.remove(player.gameData.personal.gainGoodsInfo , k)
                break
            end
        end
    end
end

skynet.server.personal = Personal
return Personal