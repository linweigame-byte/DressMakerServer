local DressCollectionSave = {
    {"lastDressId", 0, "玩家最近分配的成衣编号，首件成衣从 1 开始"},
    -- 成衣独立保存名称、创建时间、款式、人台形状和裁片外观，供图册还原。
    {"allDresses", {}, "成衣记录：[tostring(dressId)] = 成衣数据"},
    -- 同一设计重复提交完工时，按设计编号找回已入册的成衣。
    {"finishedDesignIds", {}, "已完工设计：[designId] = dressId"},
}

return DressCollectionSave
