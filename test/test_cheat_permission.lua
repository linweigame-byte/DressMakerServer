-- 在服务端根目录运行 lua54 test/test_cheat_permission.lua。
dofile("Server/Config/config.path")
package.path = lua_path
local function noop() end
local server = {gameConfig = {IsTest = function() return true end}}
package.loaded.skynet = {server = server, getenv = function() return "100" end, GetTime = os.time}
for name in ([[
    GameCmd RedisCache ServerManage AccountCenter PlayerRecord Test Game2GameCMD ToAllGameCMD Gm Personal
    skynet.db.mysql skynet.socket skynet.crypt http.httpd http.sockethelper http.url
]]):gmatch("%S+") do
    package.loaded[name] = {}
end
package.loaded.Log = {info = noop}
local changeCoinCmd = 999001
package.loaded.pb = {
    enum = function(_, name) return name == "CtChangeCoin" and changeCoinCmd or name end,
    decode = function(name, data)
        assert(name == "C2SMsgData" or name == "C2SCtChangeCoin")
        return data
    end,
    encode = function(name, data)
        assert(name == "InitMsgData" or name == "S2CMsgData" or name == "S2CCtChangeCoin")
        return data
    end,
}
server.clusterServer = require("Class").class()
server.clusterServer.IsGameServer = function() return true end
package.loaded.ClusterServer = server.clusterServer
require "Common"
local game = require "GameServer"
local center = require "PlayerCenter"
local tcp = require "TcpServer"
local types = require "DataType"
local errors = require("ErrorInfo").ErrorCode
local whiteKey = require("RedisKeyUrl").RouteWhiteList
local whitelist = {}
server.redis = {
    get = noop,
    smembers = function() return {} end,
    hget = function(_, key, id) assert(key == whiteKey) return whitelist[id] end,
    hset = function(_, key, id, value) assert(key == whiteKey) whitelist[id] = value end,
    hdel = function(_, key, id) assert(key == whiteKey) whitelist[id] = nil end,
    sismember = function() return false end,
    exists = function() return true end,
}
game.serverInfo = {}
game:Init()

local info = {accountName = "tester_100", accountStatus = types.AccountStatus_Normal}
local player = require("Player").new(7, {basicInfo = info, gameData = {}})
player.InitNoData = noop
center:Init()
local session = {userId = 7, player = player, status = center.Status_Playing,
    netType = types.NetType_WebSocket, socketId = 42}
center.playerList[7] = session
center.playerAccount2UserId[player.account] = 7

-- 用独立测试指令记录分发次数，保留正式金币处理器。
local cheat = 999998
local calls = 0
local function handle(kind, target, request, response)
    assert(target == player)
    calls = calls + 1
    response.data = kind
end
game.CheatCMD[cheat] = {"cheat", handle}
-- 故意将 999999 放进普通指令表，验证未注册的作弊器指令不会回退到普通处理器。
game.GameCMD[998999] = {"game", handle}
game.GameCMD[999999] = {"game", handle}
local function check(cmd, addr, expected, kind)
    local before = calls
    local response = tcp:TcpRecv({
        isConnect = true, netType = session.netType, socketId = 42, addr = addr,
        data = {cmd = cmd, data = {addr = "192.168.1.2", accountStatus = types.AccountStatus_White}},
    })
    assert(response.cmd == cmd and response.code == expected, tostring(response.code))
    assert(calls == before + (kind and 1 or 0))
    if kind then assert(response.data == kind) end
    if expected == 2052 then assert(response.desc == "没有权限") end
end

local external = "203.0.113.7"
local internal = "192.168.0.1"
local resource = server.resourceSystem
local route = assert(game.CheatCMD[changeCoinCmd])
assert(route[1] == resource and route[2] == resource.CtChangeCoin and not game.GameCMD[changeCoinCmd])
player.gameData.resourceSave = {coin = 100, isEverInit = true}

-- 走正式权限校验和金币指令，核对回包、实际存档与下次登录的余额。
local function changeCoin(addr, amount, code, balance)
    local response = tcp:TcpRecv({
        isConnect = true, netType = session.netType, socketId = 42, addr = addr,
        data = {cmd = changeCoinCmd, data = {amount = amount}},
    })
    assert(response.cmd == changeCoinCmd and response.code == code)
    assert(response.data.coin == (code == 0 and balance or nil))
    assert(player.gameData.resourceSave.coin == balance and resource:GetLoginData(player).coin == balance)
end

changeCoin(external, 50, errors.NoRight, 100)
changeCoin(internal, 50, 0, 150)
changeCoin(internal, -60, 0, 90)
changeCoin(internal, -91, errors.CoinNotEnough, 90)
changeCoin(internal, 0, errors.ErrRequestParam, 90)
changeCoin(internal, nil, errors.ErrRequestParam, 90)
changeCoin(internal, -90, 0, 0)
changeCoin(internal, 2147483647, 0, 2147483647)
changeCoin(internal, 1, errors.ErrRequestParam, 2147483647)
changeCoin(internal, -2147483648, errors.CoinNotEnough, 2147483647)
changeCoin(internal, -2147483647, 0, 0)

check(cheat, external, 2052)
check(cheat, nil, 2052)
for _, addr in ipairs({"", "192.168", "192.1680.1.2", "192.168.256.2", "192.168.1.300", "192.168.1.2.example"}) do
    check(cheat, addr, 2052)
end
check(cheat, "192.168.0.1", 0, "cheat")
info.lastLoginIP = "192.168.0.1"
check(cheat, external, 2052)

-- 复用登录时的 UID 白名单和在线 GM 的完整账号白名单。
whitelist.tester = "test"
player:Init({data = {}})
check(cheat, external, 0, "cheat")
whitelist.tester = nil
player:Init({data = {}})
check(cheat, external, 2052)
game:GMAddWhiteList({account = player.account, remark = "test"})
changeCoin(external, 25, 0, 25)
check(cheat, nil, 0, "cheat")
check(cheat, "192.168.1.2", 0, "cheat")
game:GMRemoveWhiteList({account = player.account})
changeCoin(external, -25, errors.NoRight, 25)
check(cheat, external, 2052)

-- 校验指令分段，以及已掉线和已被替换的连接。
session.netType = types.NetType_Tcp
check(cheat, "192.168.255.254", 0, "cheat")
check(998999, external, 0, "game")
check(999000, external, 2052)
check(999999, "192.168.1.2", errors.NoUnlockFunc)
check(1000000, "192.168.1.2", errors.MsgTypeError)
session.status = center.Status_Offline
check(cheat, "192.168.1.2", errors.UserOffline)
session.status, session.socketId = center.Status_Playing, 43
check(cheat, "192.168.1.2", errors.NoExistSocketId)
print("PASS cheat permissions, account changes, connection IP and coin changes")
