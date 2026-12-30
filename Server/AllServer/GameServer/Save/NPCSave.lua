local NPCSave = {
    -- 每位顾客只保存最近一次确认的三围，后续委托可直接沿用。
    {"allMeasurements", {}, "顾客三围（厘米）：[npcId] = {chest, waist, hips}"},
}

return NPCSave
