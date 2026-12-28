local skynet = require "skynet"
local oo = require "Class"
local log = require "Log"
local errorInfo = require "ErrorInfo"
local pb = require "pb"

local Test = oo.class();

function Test:Init()
    log.info("Init test.lua script.")
end

skynet.server.test = Test;
return Test;