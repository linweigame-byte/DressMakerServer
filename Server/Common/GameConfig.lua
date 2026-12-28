local skynet = require "skynet"
local oo = require "Class"
local log = require "Log"
local protoc = require "protoc"
local pb = require "pb"
local json =require "json"
local dataType = require "DataType"
local GameConfig = oo.class()
local tableUtility = require "TableUtility"

--配置类型
GameConfig.ConfigType_Main = { "Main" , "GameConfig" }      --配置类型1 参数1 客户端发来的字段 参数2 具体配置的文件夹名
GameConfig.ConfigType_A = { "A" , "GameConfigA" }               --配置类型2
GameConfig.ConfigType_B = { "B" , "GameConfigB" }                --配置类型3

--获取类型
function GameConfig:GetConfigType( configType  , paramId )
    if paramId < 1 or paramId > 2 or not self["ConfigType_"..configType ] then
        return nil
    end

    return self["ConfigType_"..configType ][ paramId ]
end

function GameConfig:GetClusterServerConfig( name )
    for k, v in pairs(skynet.server.gameConfig.ClusterServerConfig) do
        if name == v.serverName then
            return v
        end
    end
end

--配置进行扩展
function GameConfig:ExpendConfig()
    local tmpConfig = {}
    for k1, v1 in pairs( self.ClusterServerConfig ) do
        for i = 1, v1.groupCount, 1 do
            local offset = ( i - 1 )
            local newCfg = {}
            for k2, v2 in pairs( v1 ) do
                newCfg[ k2 ] = v2
            end

            newCfg.serverId = newCfg.serverId + offset
            newCfg.clusterPort = newCfg.clusterPort + offset

            --组装HTTP端口
            if 0 ~= newCfg.httpPort then
                newCfg.httpPort = newCfg.httpPort + offset
                if self:IsOnline() then
                    local domain = self.BasicConfig[ "domain"..newCfg.hardware ]
                    self.BasicConfig.domain = domain
                    newCfg.httpUrl = string.format("https://%s/Game%d/" ,  domain , newCfg.httpPort )
                else
                    newCfg.httpUrl = string.format("http://%s:%s/" , newCfg.externalIp , newCfg.httpPort )
                end
            end

            --组装TCP端口
            if 0 ~= newCfg.tcpPort then
                newCfg.tcpPort = newCfg.tcpPort + offset
            end
            
            --组装WS端口
            if 0 ~= newCfg.webSocketPort then
                newCfg.webSocketPort = newCfg.webSocketPort + offset
                if self:IsOnline() then
                    local domain = self.BasicConfig[ "domain"..newCfg.hardware ]
                    newCfg.webSocketUrl = string.format("wss://%s/Game%d" , domain , newCfg.webSocketPort )
                else
                    newCfg.webSocketUrl = string.format("ws://%s:%d" , newCfg.internalIp , newCfg.webSocketPort )
                end
            end
            table.insert( tmpConfig , newCfg)
        end
    end

    self.ClusterServerConfig = tmpConfig
end

function GameConfig:LoadConfig()
    log.info("开始加载配置")
    local cmd = string.format("find %s -name *.config","Server")
    local fp = io.popen(cmd)
    for filename in fp:lines() do
        self:LoadOneConfig(filename)
    end
    fp:close()

    self:ExpendConfig()

    --加载屏蔽词
    GameConfig.MaskWords = {}
    local fp = io.open("Server/Config/屏蔽词.txt")
    if fp then
        local keyWords = fp:read "*a"
        GameConfig.MaskWords = skynet.server.common:Split( keyWords , "|") 
    end

    log.info("结束加载配置")
end

function GameConfig:LoadOneConfig(filename)

    local newModule = {}
    if filename then
        local f = assert(io.open(filename))
        local source = f:read "*a"
        f:close()
        assert(load(source, "@"..filename, "t", newModule))()
    end

    for name,config in pairs(newModule) do
        GameConfig[name] = config
        --log.info(string.format("加载配置文件 %s 变量名 %s",filename, name))
    end
end

--载入JSON配置
function GameConfig:LoadJson()
    log.info("开始加载JSON配置")
    local cmd = string.format("find '%s' -name '*.json'","Server/Config/".. self:GetConfigType( "Main" , 2 ))
    local fp = io.popen(cmd)
    for filename in fp:lines() do
        self:LoadOneJson( self:GetConfigType( "Main" , 2 ) , filename)
    end

    --部分数据特殊处理
    self:SpecialDataProcess()

    fp:close()
    log.info("结束加载JSON配置")
end

function GameConfig:LoadOneJson( cfgName , filename)
    if filename then
        local f = assert(io.open(filename))
        local source = f:read("*all")
        f:close()

        --local startPos = string.find(filename ,"GameConfig/") + #"GameConfig/"
        local startPos = string.find(filename ,cfgName.."/") + #(cfgName.."/")
        local endPos = string.find(filename ,"_" ) - 1
        local newFileName = string.sub(filename,startPos ,endPos)
        if "SValue" == newFileName then
            if self:GetConfigType( "Main" , 2 ) == cfgName then
                GameConfig[ newFileName ] = json:decode(source)
            else
                GameConfig[ cfgName .."_".. newFileName ] = json:decode(source)
            end
        else
            if self:GetConfigType( "Main" , 2 ) == cfgName then
                local items = json:decode(source)["items"]
                if items[1].id == nil then
                    GameConfig[newFileName] = items
                    --log.debug(string.format("not have id fileName : %s, isnull: %s", newFileName, tostring(items == nil)))
                else
                    local map = {}
                    for k, item in pairs(items) do
                        map[item.id] = item
                    end
                    GameConfig[newFileName] = map
                end
            else
                GameConfig[ cfgName .."_".. newFileName ] = json:decode(source)["items"]
            end
        end
        --log.info(string.format("加载配置文件 %s 变量名 %s",filename, newFileName))
    end
end

-- 特殊数据处理
function GameConfig:SpecialDataProcess()
    
end

--载入PB协议
function GameConfig:LoadProto()
    log.info("开始加载ProtoBuf")
    local cmd = string.format("find %s -name *.proto","Server")
    local fp = io.popen(cmd)
    for filename in fp:lines() do
        self:LoadOneProto(filename)
    end
    fp:close()

    log.info("结束加载ProtoBuf")
end

function GameConfig:LoadOneProto(filename)
    local newModule = {}
    if filename then
        local f = assert(io.open(filename))
        --log.info("加载ProtoBuf文件" , filename)
        local source = f:read "*a"
        f:close()
        protoc:load(source)
    end
end

--获取当前服的集群配置
function GameConfig:GetCurClusterServerCfg( id )
    for k, v in pairs( self.ClusterServerConfig ) do
        if id == v.serverId then
            return v
        end
    end
    return nil
end

--获取玩家当前配置
function GameConfig:GetPlayerCurCfg( player , cfgName , id )
    local cfg = self[ cfgName ]     --默认主配置
    if self:GetConfigType("A" , 1) == player.basicInfo.configType and self[ self:GetConfigType( "A" , 2 ) .. "_"..cfgName ] then
        cfg = self[ self:GetConfigType( "A" , 2 ).."_"..cfgName ]
    elseif self:GetConfigType("B" , 1) == player.basicInfo.configType and self[ self:GetConfigType( "B" , 2 ) .. "_"..cfgName ] then
        cfg = self[ self:GetConfigType( "B" , 2 ).."_"..cfgName ]
    end

    if "Level" == cfgName then
        for k, v in pairs( cfg ) do
            if id == v.level then
                return v
            end
        end
    else
        for k, v in pairs( cfg ) do
            if id == v.id then
                return v
            end
        end
    end
    return nil
end

--获取玩家所有配置
function GameConfig:GetPlayerAllCfg( player , cfgName )
    local configType = nil
    if nil == player then
        configType = "Main"             --player为空就直接取主配置
    else
        configType = player.basicInfo.configType
    end
    
    local cfg = self[ cfgName ]
    if self:GetConfigType("A" , 1) == configType and self[ self:GetConfigType( "A" , 2 ) "_" .. cfgName ] then
        cfg = self[ self:GetConfigType( "A" , 2 ) .. "_"..cfgName ]
    elseif self:GetConfigType("B" , 1) == configType and self[ self:GetConfigType( "B" , 2 ) .."_"..cfgName ] then
        cfg = self[ self:GetConfigType( "B" , 2 ) .. "_"..cfgName ]
    end
    return cfg
end

--获取玩家所有配置
function GameConfig:GetAllCfg( cfgName )

    return self[ cfgName ]
end

--获取玩家配置数据长度
function GameConfig:GetCfgLength(cfgName)
    return #self[cfgName]
end

--获取玩家所有配置
function GameConfig:GetCurCfg( cfgName , id )
    return self[cfgName][id]
end

--获取玩家配置
function GameConfig:GetCurCfgByParamName(cfgName, paramName, value)
    for k, v in pairs( self[ cfgName ] ) do
        if value == v[paramName] then
            return v
        end
    end
    return nil
end

--获取购买货币信息
function GameConfig:GetBuyMoney( player , cfgName , id )
    local cfgCur = skynet.server.gameConfig:GetPlayerCurCfg( player , cfgName , id )
    if dataType.MoneyType_No == cfgCur.currencyBuy then
        return cfgCur.currencyBuy , 0
    elseif dataType.MoneyType_Coin == cfgCur.currencyBuy then
        return cfgCur.currencyBuy , cfgCur.coin
    elseif dataType.MoneyType_Map == cfgCur.currencyBuy then
        return cfgCur.currencyBuy , cfgCur.mapCoin
    elseif dataType.MoneyType_Volute == cfgCur.currencyBuy then
        return cfgCur.currencyBuy , cfgCur.voluteCoin
    end
end

--是否正式服
function GameConfig:IsOnline()
    return self.BasicConfig.isOnline
end

--是否开启测试
function GameConfig:IsTest()
    return self.BasicConfig.isTest or false
end

--是否开启审核
function GameConfig:IsAudit()
    return self.BasicConfig.isAudit
end

skynet.server.gameConfig = GameConfig
return GameConfig