local DressMakeSave = {
    {"isEverInit", false, "是否已初始化制衣款式"},
    {"allUnlockedBodices", {}, "已解锁衣身：[衣身 ID] = true"},
    {"allUnlockedCollars", {}, "已解锁领口：[领口 ID] = true"},
    {"allUnlockedSkirts", {}, "已解锁裙摆：[裙摆 ID] = true"},
    {"allUnlockedSleeves", {}, "已解锁袖子：[袖子 ID] = true"},

    -- 重新设计时保留当前顾客、委托、量体结果和款式选择。
    {"npcId", "", "当前顾客 ID"},
    {"questId", "", "当前委托 ID"},
    {"measurements", {}, "顾客三围（厘米）"},
    {"bodiceId", "", "衣身 ID"},
    {"collarId", "", "领口 ID"},
    {"skirtLayer1Id", "", "第一层裙摆 ID"},
    {"skirtLayer2Id", "", "第二层裙摆 ID"},
    {"skirtLayer3Id", "", "第三层裙摆 ID"},
    {"leftSleeveId", "", "左袖 ID"},
    {"rightSleeveId", "", "右袖 ID"},

    {"lastDesignId", 0, "玩家最近分配的设计编号，清空当前设计时保留"},
    {"designId", "", "当前设计编号，空字符串表示尚未确认设计"},
    {"patternSize", {}, "确认设计时的制版尺寸（厘米）"},
    {"mannequinShape", {}, "人台变形参数，范围 0 到 1"},
    {"panels", {}, "裁片状态：[全局唯一的裁片 ID] = 裁片数据"},
    {"sewnJoinQuality", {}, "已缝接缝：[接缝 ID] = 质量，0 分也表示已缝"},
}

return DressMakeSave
