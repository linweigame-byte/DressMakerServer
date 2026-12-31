-- 在服务端根目录执行 lua54 test/test_player_day_rollover.lua。
dofile("Server/Config/config.path")
package.path = lua_path

-- 加载实际游戏定时器，用协程推进每次轮询，跳过服务启动和外部连接。
local skynet = {
    getenv = function() return "100" end,
    start = function() end,
    sleep = coroutine.yield,
}
package.loaded.skynet = skynet
for name in ([[
    Include GameCmd DB pb skynet.manager skynet.cluster skynet.socket
    skynet.db.redis skynet.db.mysql skynet.crypt
]]):gmatch("%S+") do
    package.loaded[name] = {}
end
package.loaded.ClusterServer = {IsGameServer = function() return true end}
package.loaded.Log = {info = function(message, system, err)
    -- GameTimer 会捕获各系统的异常，测试必须将其报告为失败。
    if err then error(string.format("%s %s: %s", message, system, err)) end
end}
dofile("Server/Start.lua")
local now = os.time({year = 2023, month = 12, day = 31, hour = 23, min = 59, sec = 55})
skynet.GetTime = function() return now end
local server = skynet.server
require "Common"
require "PlayerRecord"
local center = require "PlayerCenter"
local Player = require "Player"
local json = require "json"

-- 记录真实建表请求，检查日期和执行次数。
local queries = {}
server.gameConfig = {DBInfoConfig = {playerTableCount = 1}}
server.db = {QueryPlayer = function(_, index, sql)
    assert(index == 1)
    queries[#queries + 1] = sql
end}
server.gameServer = {curServerConfig = {}}

local info = {userID = 7, accountName = "test", lastLoginTime = now, lastGameTime = now}
local data = {}
require("DBData"):Traversal(data, require("PlayerFields").InitGameData)
data.resourceSave.coin = 123
data.storageSave.allFabrics.CottonDarkGrey = {length = 2.5, startOffset = 0.5}
data.dressMakeSave.questId = "quest1"
local player = Player.new(info.userID, {basicInfo = info, gameData = data})
center:Init()
center.playerList[info.userID] = {player = player, account = player.account, status = center.Status_Playing}
local saved, basic = json:encode(data), json:encode(info)

-- 午夜前、跨日时和同日下一轮各执行一次，玩家持续在线，只有新日期触发建表。
local tick = coroutine.wrap(skynet.GameTimer)
tick(500)
assert(#queries == 0)
now = now + 5
tick()
assert(#queries == 1 and queries[1] == string.format(require("SqlUrl").createPlayerRecord, 2024, 1, 1))
now = now + 5
tick()
assert(#queries == 1)
assert(center:IsPlaying(info.userID) and center:GetPlayer(info.userID) == player)
assert(json:encode(player.basicInfo) == basic and json:encode(player.gameData) == saved)
print("PASS online day rollover and daily player record table")
