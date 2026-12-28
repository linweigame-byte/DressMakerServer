local StringUtility = {}

function StringUtility:StringToTable(s)
    local tb = {}
    for utfChar in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
        table.insert(tb, utfChar)
    end
    return tb
end

function StringUtility:GetUTFLen(s, cnNums)
    if cnNums == nil then
        cnNums = 2
    end
    local sTable = self:StringToTable(s)
    local len = 0
    local charLen = 0

    for i = 1, #sTable, 1 do
        local utfCharLen = string.len(sTable[i])
        if utfCharLen > 1 then
            --长度>1认为是中文
            charLen = cnNums
        else
            charLen = 1
        end

        len = len + charLen
    end

    return len
end

return StringUtility