local DressMakeSave = {
    {"isEverInit", false, "是否已初始化制衣款式"},
    {"allUnlockedBodices", {}, "已解锁衣身：[衣身 ID] = true"},
    {"allUnlockedCollars", {}, "已解锁领口：[领口 ID] = true"},
    {"allUnlockedSkirts", {}, "已解锁裙摆：[裙摆 ID] = true"},
    {"allUnlockedSleeves", {}, "已解锁袖子：[袖子 ID] = true"},

    {"lastDesignId", 0, "玩家最近分配的设计编号，清空当前设计时保留"},
    -- 确认设计后记录 designId、npcId、questId、顾客三围、款式、纸样尺寸和人台形状。
    -- 裁片 ID 全局唯一，panels[panelId] 保存部件类型、裁片状态、布料、裁剪坐标和 cutoutId。
    -- sewnJoinQuality[接缝 ID] 保存完成质量，0 分也表示已缝。
    {"currentDesign", {}, "当前制作进度，未确认设计时为空表"},
}

return DressMakeSave
