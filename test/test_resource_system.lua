-- 在服务端根目录执行 lua54 test/test_resource_system.lua。
dofile("Server/Config/config.path")
package.path = lua_path
package.loaded.skynet = {server = {}}
package.loaded.pb = {}
package.loaded.Log = {}

local resources = require "System.ResourceSystem"
local json = require "json"
local save = {}
require("DBData"):Traversal(save, require("Save.ResourceSave"))
local player = {gameData = {resourceSave = save}}
local coinId = require("ItemTypeConst").Coin

-- 通用接口与商店、登录共用同一份余额，恰好扣完时返回 0。
assert(resources:GetItem(player, coinId) == 0)
assert(resources:AddItem(player, coinId, 100) == 100)
assert(resources:ReduceCoin(player, 40) == 60)
assert(resources:GetLoginData(player).coin == 60)
assert(resources:ReduceItem(player, coinId, 61) == nil and save.coin == 60)
assert(resources:ReduceItem(player, coinId, 60) == 0)

-- 数字形式的字符串 ID 经 JSON 往返后仍是字典键，返回的余额与输入、存档互相独立。
local rewards = json:decode(json:encode({[coinId] = 25}))
local balances = resources:AddItems(player, rewards)
assert(balances[coinId] == 25 and balances.coin == nil and balances[tonumber(coinId)] == nil)
balances[coinId] = 0
assert(resources:GetCoin(player) == 25 and rewards[coinId] == 25)
assert(resources:AddItems(player, rewards)[coinId] == 50 and rewards[coinId] == 25)
assert(resources:HasEnoughItems(player, {[coinId] = 50}))
assert(not resources:HasEnoughItems(player, {[coinId] = 51}))
assert(save.coin == 50)
assert(resources:ReduceItems(player, {[coinId] = 51}) == nil and save.coin == 50)

-- 预查和实际增减使用相同的输入规则。每次失败后都核对完整存档。
local function checkInvalidBatch(items)
    local before = json:encode(save)
    assert(resources:HasEnoughItems(player, items) == false and json:encode(save) == before)
    assert(resources:AddItems(player, items) == nil and json:encode(save) == before)
    assert(resources:ReduceItems(player, items) == nil and json:encode(save) == before)
end

checkInvalidBatch(nil)
checkInvalidBatch(25)
checkInvalidBatch({})
checkInvalidBatch({25})
checkInvalidBatch({coin = 25})
checkInvalidBatch({[coinId] = 10, unknown = 1})
checkInvalidBatch({[coinId] = 10, [tonumber(coinId)] = 5})
assert(resources:GetItem(player, tonumber(coinId)) == nil)
assert(resources:AddItem(player, "isEverInit", 1) == nil and not save.isEverInit)
for _, amount in ipairs({0, -1, 1.5, "5", false, {}, math.huge, math.maxinteger}) do
    checkInvalidBatch({[coinId] = amount})
    assert(resources:AddItem(player, coinId, amount) == nil)
    assert(resources:ReduceItem(player, coinId, amount) == nil)
end
assert(resources:AddItem(player, coinId, nil) == nil and save.coin == 50)
assert(resources:ReduceItem(player, coinId, nil) == nil and save.coin == 50)

-- 恰好扣完和刚好达到上限均可成功，超出范围时保留原余额。
local costs = {[coinId] = 50}
assert(resources:ReduceItems(player, costs)[coinId] == 0 and costs[coinId] == 50)
assert(not resources:HasEnoughItems(player, costs))
assert(resources:AddItem(player, coinId, 2147483647) == 2147483647)
assert(resources:AddItems(player, rewards) == nil and resources:GetCoin(player) == 2147483647)
assert(resources:ReduceCoin(player, 2147483647) == 0 and resources:GetLoginData(player).coin == 0)
print("PASS resource changes, batch validation and coin limits")
