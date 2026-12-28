local skynet = require "skynet"
local oo = require "Class"
local log = require "Log"
local pb = require "pb"
local errorInfo = require "ErrorInfo"
local dataType = require "DataType"
local Web = oo.class()

function Web:Init()
end


skynet.server.web = Web
return Web