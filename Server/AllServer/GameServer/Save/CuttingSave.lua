local CuttingSave = {
    {"lastCutoutId", 0, "玩家最近分配的孔洞编号，布卷耗尽后仍保留"},
    -- 孔洞独立于当前设计，重新设计后仍保留，整卷耗尽时按布料 ID 清除。
    -- 每条记录保存部件类型、纸样 ID、布料绝对坐标（米）、角度（度）、纸样尺寸和人台形状快照。
    {"conformCutouts", {}, "永久孔洞：[布料 ID][孔洞 ID] = 孔洞记录"},
}

return CuttingSave
