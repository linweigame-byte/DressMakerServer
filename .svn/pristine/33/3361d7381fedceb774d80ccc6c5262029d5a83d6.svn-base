local skynet = require "skynet"
local oo = require "Class"
local log = require "Log"
local pb = require "pb"
local dataType = require "DataType"
local errorInfo = require "ErrorInfo"
local json = require "json"
local sqlUrl = require "SqlUrl"
local redisKeyUrl = require "RedisKeyUrl"
local clusterServer = require "ClusterServer"
local serverId = tonumber(skynet.getenv "serverId")
local Gm = oo.class()

function Gm:Init()

end

-- 获取Web消息
function Gm:WebMsg(c2sData)

    local player = {}
    
    if "GMModifyTime" == c2sData.gameMessage then
        self:WebModifyTime(player, c2sData)
    end
end

-- 修改时间
function Gm:WebModifyTime(player, c2sData)
    if not skynet.server.gameConfig:IsOnline() or skynet.server.gameConfig:IsTest() then
        if 1 == c2sData.cmdType then
            -- 还原
            skynet.AddTime = 0
            log.info("时间还原 最新时间 ", skynet.server.common:GetStrTime(skynet:GetTime()))
        elseif 2 == c2sData.cmdType then
            -- 推进
            local addTime = c2sData.changeTime
            if addTime > 0 then
                skynet.AddTime = skynet.AddTime + addTime
                log.info("修改时间 最新时间 ", skynet.server.common:GetStrTime(skynet:GetTime()))
            else
                log.info("时间错误")
            end
        elseif 3 == c2sData.cmdType then
            -- 设置
            local addTime = c2sData.changeTime - skynet:GetTime()
            if addTime > 0 then
                skynet.AddTime = skynet.AddTime + addTime
                log.info("修改时间 最新时间 ", skynet.server.common:GetStrTime(skynet:GetTime()))
            else
                log.info("时间错误")
            end
        end
    end
end

skynet.server.gm = Gm
return Gm
