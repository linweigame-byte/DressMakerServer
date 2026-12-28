local skynet = require "skynet"
local log = require "Log"
local redisKeyUrl = require "RedisKeyUrl"
local tableUtility = require "TableUtility"

-- 玩家在线的临时数据
local PlayerTempData = {}
PlayerTempData.__index = PlayerTempData

function PlayerTempData:ctor()
    local tempData = {}
    setmetatable(tempData, self)

    --这里初始化tempData的数据结构

    return tempData
end

function PlayerTempData:Init()

end

return PlayerTempData
