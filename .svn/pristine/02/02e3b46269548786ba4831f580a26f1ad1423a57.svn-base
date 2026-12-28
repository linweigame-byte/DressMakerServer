local log = require "Log"

local TableUtility = {}

--table 扩展

function table.TryGetValue(tableObj, key, defaultValue)
    local value = tableObj[key]
    if value == nil then
        return defaultValue
    end

    return value
end

function table.insertMulti(taleObj, value, times)
    if times == nil then
        times = 1
    end

    for i = 1, times, 1 do
        table.insert(taleObj, value)
    end
end

function table.containKey(tableObj, key)
    return self:ContainKey(tableObj, key)
end

function table.containValue(tableObj, value)
    return self:ContainValue(tableObj, value)
end

function table.deeoCopy(sourceTable)
    local copy = {}
    for k, v in pairs(sourceTable) do
        if type(v) == "table" then
            copy[k] = table.deeoCopy(v)
        else
            copy[k] = v
        end
    end

    return copy
end

function table.removeValue(tableObj, value)
    for k, v in pairs(tableObj) do
        if v == value then
            table.remove(tableObj, k)
            return true
        end
    end

    return false
end

--打乱table顺序
function table.shuffle(tableObj)
    if tableObj == nil or #tableObj == 0 then
        return
    end

    for i = 1, #tableObj, 1 do
        local random = math.random(1, #tableObj)
        local tmp = tableObj[i]
        tableObj[i] = tableObj[random]
        tableObj[random] = tmp
    end
end

function table.logAll(tableObj)
    if tableObj == nil then
        log.debug("table is nil")
        return
    end
    
    log.debug(string.format("table.length : %d", TableUtility:TableLength(tableObj)))

    for k, v in pairs(tableObj) do
        if type(v) == "table" then
            log.debug("log table :", tostring(k))
            table.logAll(v)
        else
            log.debug(string.format("key: %s, value: %s", tostring(k), tostring(v)))
        end
    end
end

function table.logAllKeys(tableObj)
    if tableObj == nil then
        log.debug("table is nil")
        return
    end
    
    log.debug(string.format("table.length : %d", TableUtility:TableLength(tableObj)))

    for k, v in pairs(tableObj) do
        log.debug(string.format("key: %s", tostring(k)))
    end
end

function table.logAllValues(tableObj)
    if tableObj == nil then
        log.debug("table is nil")
        return
    end
    
    log.debug(string.format("table.length : %d", TableUtility:TableLength(tableObj)))

    for k, v in pairs(tableObj) do
        log.debug(string.format("value: %s", tostring(v)))
    end
end

function TableUtility:ContainKey(tableObj, key)
    if tableObj == nil then
        return false
    end

    for k, v in pairs(tableObj) do
        if k == key then
            return true
        end
    end

    return false
end

function TableUtility:ContainValue(tableObj, value)
    if tableObj == nil then
        return false
    end

    for k, v in pairs(tableObj) do
        if v == value then
            return true
        end
    end

    return false
end

--获取table的长度
function TableUtility:TableLength(tableObj)
    if tableObj == nil then
        return 0
    end

    local sum = 0
    for k, v in pairs(tableObj) do
        sum = sum + 1
    end

    return sum
end

--获取table首个对象
function TableUtility:GetTableFirstItem(tableObj)
    if tableObj == nil then
        return nil
    end

    if tableObj[1] ~= nil then
        return tableObj[1]
    end

    for k, v in pairs(tableObj) do
        return v;
    end

    return nil
end

--获取返回
function TableUtility:GetRangeItems(tableObj, startIndex, amount)
    local results = {}
    if amount <= 0 then
        return results
    end

    local index = 1
    local tmpAmount = 0
    for k, v in pairs(tableObj) do
        if index >= startIndex then
            table.insert(results, v)
            tmpAmount = tmpAmount + 1

            if tmpAmount == amount then
                return results
            end
        end

        index = index + 1
    end

    return results
end

--获取table键的最大值
function TableUtility:GetTableMaxKey(tableObj)
    local max = nil
    
    for k, v in pairs(tableObj) do
        if max == nil then
            max = k
        elseif k > max then
            max = k
        end
    end

    return max
end

--获取table键的最小值
function TableUtility:GetTableMinKey(tableObj)
    local min = nil

    for k, v in pairs(tableObj) do
        if min == nil then
            min = k
        elseif k < min then
            min = k
        end
    end

    return min
end

--获取table值的最大值
function TableUtility:GetTableMaxValue(tableObj)
    local max = nil

    for k, v in pairs(tableObj) do
        if max == nil then
            max = v
        elseif v > max then
            max = v
        end
    end

    return max
end

--获取table值的最小值
function TableUtility:GetTableMinValue(tableObj)
    local min = nil
    
    for k, v in pairs(tableObj) do
        if min == nil then
            min = v
        elseif v < min then
            min = v
        end
    end

    return min
end

--根据数据随机一个随机数组出来
function TableUtility:RandomArrayTable(tableObj, num)
    local result = {}
    local num = num or #tableObj

    log.info("TableUtility: try random array table loop")
    while #tableObj ~= 0 do
        local ran = math.random(1, #tableObj)
        table.insert(result, tableObj[ran])
        table.remove(tableObj, ran)
        num = num - 1
        if num == 0 then
            break
        end
    end
    log.info("TableUtility: end random array table loop")

    return result
end

--获取数组中随机一个值
function TableUtility:GetRandomValue(tableObj)
    local ran = math.random(1, self:TableLength(tableObj))
    if #tableObj == 0 then
        local index = 1
        for k, v in pairs(tableObj) do
            if index == ran then
                return v
            else
                index = index + 1
            end
        end
    else
        return tableObj[ran]
    end
end

function TableUtility:GetRandomKeyValuePair(tableObj)
    local ran = math.random(1, self:TableLength(tableObj))
    if #tableObj == 0 then
        local index = 0
        for k, v in pairs(tableObj) do
            if index == ran then
                return {key = k, value = v}
            else
                index = index + 1
            end
        end
    else
        return {key = ran, tableObj[ran]}
    end
end

function TableUtility:ArrayAddAll(sourceTable, dataTable)
    if dataTable == nil or #dataTable == 0 then
        return
    end

    for i = 1, #dataTable, 1 do
        table.insert(sourceTable, dataTable[i])
    end
end

function TableUtility:TableKeys(tableObj)
    local keys = {}
    for k, v in pairs(tableObj) do
        table.insert(keys, k)
    end

    return keys
end

--数组插入值，但是不重复
function TableUtility:InsertToArrayNoRepeat(tableObj, value)
    if tableObj == nil then
        return
    end
    
    for i, v in ipairs(tableObj) do
        if v == value then
            return
        end
    end

    table.insert(tableObj, value)
end

return TableUtility