
local skynet = require "skynet"
local clusterServer = require "ClusterServer"
local serverId = tonumber(skynet.getenv "serverId")

--Common目录
require "Common"
require "Timer"
require "GameCmd"
require "GameConfig"
require "Monitor"

--Lib目录
require "Class"
require "HttpServer"
require "HttpClient"
require "TcpServer"
require "ClusterServer"

--各种服务器
if clusterServer:IsCenterServer( serverId ) then
    require "CenterServer"
elseif clusterServer:IsRouteServer( serverId ) then
    require "RouteServer"
elseif clusterServer:IsPayServer( serverId ) then
    require "PayServer"
elseif clusterServer:IsGameServer( serverId ) then
    require "GameServer"
end

