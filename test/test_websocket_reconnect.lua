-- 在项目根目录运行 lua54 test/test_websocket_reconnect.lua。模拟网络、Redis 和服务调度。
local modules = package.loaded
local function noop() end
for name in ([[
    GameCmd json SqlUrl RedisKeyUrl RedisCache ServerManage PlayerRecord Test Game2GameCMD
    ToAllGameCMD Gm Personal skynet.db.mysql Player PlayerFields TableUtility skynet.manager
    skynet.service http.httpd http.url DBData Queue
]]):gmatch("%S+") do
    modules[name] = {}
end
modules.Class = { class = function() return {} end }
modules.DataType = { NetType_WebSocket = 2, NetType_Tcp = 1 }
modules.ErrorInfo = { Suc = 0 }
modules.ClusterServer = { IsGameServer = function() return true end }
modules.Log = { info = function(message)
    assert(not tostring(message):find("stack traceback", 1, true), message)
end }
modules.pb = {
    enum = function(_, cmd) return cmd end,
    encode = function(name, data) return data.cmd or name end
}

local dispatch, waiting, online, offlineCount, shutdown, writeFails
local events, commands, frames = {}, {}, {}
local server = {
    gameConfig = { GetPlayerAllCfg = noop },
    clusterServer = modules.ClusterServer,
    personal = { SetDetail = function(_, _, _, value) online = value end },
    redis = { hset = noop },
    playerRecord = { Add = function() offlineCount = offlineCount + 1 end }
}
local skynet = {
    server = server, AddTime = 0,
    getenv = function() return "100" end, GetTime = os.time,
    start = function(f) f() end,
    dispatch = function(_, f) dispatch = f end,
    wait = function() coroutine.yield("waiting") end,
    wakeup = function(co) waiting = co end,
    send = function(service, _, cmd, event)
        assert(service == "StartServer" and cmd == "TcpMsg" and event.isConnect == false)
        events[#events + 1] = event
    end
}
modules.skynet = skynet
modules["skynet.socket"] = {
    start = noop, close = noop,
    shutdown = function(id) shutdown = id end,
    read = function() return coroutine.yield("reading") end,
    write = function(_, data)
        if writeFails then return false end
        frames[#frames + 1] = data
        return true
    end
}
modules["http.internal"] = {
    recvheader = function(_, lines) lines[1] = "GET / HTTP/1.1" return "" end,
    parseheader = function()
        return { upgrade = "websocket", host = "test", connection = "upgrade",
            ["sec-websocket-key"] = "test", ["sec-websocket-version"] = "13" }
    end
}
modules["skynet.crypt"] = {
    base64decode = function() return string.rep("x", 16) end,
    sha1 = noop, base64encode = function() return "test" end
}

package.path = "lualib/?.lua;Server/AllServer/GameServer/?.lua;" .. package.path
local ws = require "http.websocket"
local pc = dofile("Server/Common/Player/PlayerCenter.lua")
modules.PlayerCenter = pc
local ac = dofile("Server/AllServer/GameServer/AccountCenter.lua")
modules.AccountCenter = ac
local gs = dofile("Server/AllServer/GameServer/GameServer.lua")
local tcp = dofile("Server/Lib/Tcp/TcpServer.lua")
assert(loadfile("Server/Lib/Http/WebSocket.lua", "t", setmetatable({print = noop}, {__index = _G})))("agent", 3)

local function send(service, _, cmd, id, agent, body)
    assert(service == "WebSocketAgent" and id == 14 and agent == 3)
    commands[#commands + 1] = cmd
    dispatch(0, 0, id, cmd == "KickUserOffline" and "WebSocketAgentClose" or "WebSocketAgentData", body)
    return {code = 0}
end

local function resume(co, ...)
    local ok, result = coroutine.resume(co, ...)
    assert(ok, result)
    return result
end

local info = { userID = 1, accountName = "test", hardwareCode = "device", dbIndex = 1 }
local function login(id)
    pc:UserEnter({ netType = 2, socketId = id, agentId = id == 14 and 3 or 4,
        data = {hardwareCode = "device"} }, {basicInfo = info})
    assert(pc:IsPlaying(1) and pc:Get(1).socketId == id and online)
end

local function connect()
    pc:Init()
    pc.playerList[1] = { netType = 2, socketId = 14, agentId = 3, status = pc.Status_Playing,
        account = "test", userId = 1, pingTime = 0, player = {basicInfo = info, CalcGameTime = noop, Init = noop} }
    events, commands, frames = {}, {}, {}
    online, offlineCount, writeFails, shutdown, waiting = true, 0, false, nil, nil
    skynet.call = send
    local co = coroutine.create(function() dispatch(0, 0, 14, "ws", "test:1234") end)
    assert(resume(co) == "reading")
    return co
end

local close = string.char(0x88, 0)
for _, mode in ipairs({"normal", "error"}) do
    local co = connect()
    resume(co, mode == "normal" and close or false)
    assert(#events == 1 and coroutine.status(co) == "dead")
    tcp:TcpRecv(events[1])
    tcp:TcpRecv(events[1])
    assert(not pc:IsPlaying(1) and not online and offlineCount == 1)
    gs:SendMsgToUser(1, "Ping", {})
    login(15)
    assert(#commands == 0)
end

-- 先重登、后收到旧连接断线通知。旧连接的发送队列也可能还没处理完。
local co = connect()
resume(co, close)
local count = #frames
login(15)
dispatch(0, 0, 14, "WebSocketAgentData", "late")
tcp:TcpRecv(events[1])
assert(#frames == count and online and pc:IsPlaying(1) and offlineCount == 0)

-- 同一连接重复登录不能自踢。正常顶号必须先通知，再关闭旧连接。
co = connect()
login(14)
assert(#commands == 0)
assert(not pcall(ws.trywrite, 14, "test", "bad-format"))
login(15)
assert(table.concat(commands, ",") == "OccuAccount,KickUserOffline")
assert(frames[3] == "00000011OccuAccount")
resume(co, false)
tcp:TcpRecv(events[1])
assert(online and offlineCount == 0)

-- 旧连接断线回调在顶号等待期间到达，排队后必须重新核对连接号。
co = connect()
skynet.call = function(...)
    local result = send(...)
    if #commands == 2 then coroutine.yield("closing") end
    return result
end
local entering = coroutine.create(function() login(15) end)
assert(resume(entering) == "closing")
resume(co, false)
collectgarbage()
local leaving = coroutine.create(function() tcp:TcpRecv(events[1]) end)
assert(resume(leaving) == "waiting")
resume(entering)
assert(waiting == leaving)
resume(leaving)
assert(online and pc:IsPlaying(1) and offlineCount == 0)

-- 包头无效时应关闭对应连接。
co = connect()
assert(resume(co, string.char(0x82, 8)) == "reading")
resume(co, "bad-size")
assert(#events == 1 and events[1].socketId == 14 and coroutine.status(co) == "dead")

-- 写入时底层 socket 失败，关闭连接并由接收循环上报。
co = connect()
writeFails = true
dispatch(0, 0, 14, "WebSocketAgentData", "data")
assert(shutdown == 14)
resume(co, false)
assert(#events == 1)

-- 请求处理期间旧连接被关闭，迟到的登录回包不能再写入。
co = connect()
skynet.call = function()
    dispatch(0, 0, 14, "WebSocketAgentClose")
    return "late reply"
end
assert(resume(co, string.char(0x82, 9)) == "reading")
resume(co, "00000001x")
assert(#frames == 2 and #events == 1 and coroutine.status(co) == "dead")

-- 超时处理在 Redis 调用中挂起，此时重登要等掉线处理完成。
co = connect()
gs.curServerConfig = { CheckPingTimeout = 180, CheckOfflineUserTime = 1200 }
ac.queueAccount = {{ IsExist = function() return false end }}
server.redis.hset = function() coroutine.yield("redis") end
local timeout = coroutine.create(function() assert(ac:CheckOfflineUser()) end)
assert(resume(timeout) == "redis")
entering = coroutine.create(function() login(15) end)
assert(resume(entering) == "waiting")
resume(timeout)
assert(waiting == entering and offlineCount == 1 and commands[1] == "KickUserOffline")
resume(entering)
resume(co, false)
tcp:TcpRecv(events[1])
assert(online and pc:IsPlaying(1) and offlineCount == 1)
print("PASS websocket reconnect")
