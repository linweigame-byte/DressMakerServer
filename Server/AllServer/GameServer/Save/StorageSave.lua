local StorageSave = {
    {"isEverInit", false, "是否已初始化库存"},
    -- length 和 startOffset 的单位为米。
    {"allFabrics", {}, "布卷：[布料 ID] = {rollId, length, startOffset}"},
    {"allAccessories", {}, "配饰：[配饰 ID] = 数量"},
}

return StorageSave
