local StorageSave = {
    {"isEverInit", false, "是否已初始化库存"},
    -- 布卷记录 {id, rollId, length, startOffset}，长度和起点单位为米。
    {"allFabrics", {}, "布卷列表"},
    -- 配饰记录 {id, amount}。
    {"allAccessories", {}, "配饰列表"},
}

return StorageSave
