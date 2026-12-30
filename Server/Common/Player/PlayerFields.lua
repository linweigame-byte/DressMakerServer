local skynet = require "skynet"
local oo = require "Class"
local dbData = require "DBData"
local dataType = require "DataType"
local ResourceSave = require "Save.ResourceSave"
local StorageSave = require "Save.StorageSave"
local ShopSave = require "Save.ShopSave"
local DressMakeSave = require "Save.DressMakeSave"
local CuttingSave = require "Save.CuttingSave"
local NPCSave = require "Save.NPCSave"
local DressCollectionSave = require "Save.DressCollectionSave"
local PlayerFields = oo.class(dbData)

--[[下面一条数据代表一个字段
参数字段信息：
参数1：字段名称 , 
参数2：字段具体值 ，可能是数字、字符串和表
参数3：备注信息]]

-- 玩家基础信息
PlayerFields.InitBasicInfo = {{"dbIndex", 0, "玩家DB索引"}, {"userID", 0, "用户ID"},
                              {"platform", "", "平台（系统 ）"}, -- 由Apple转为ios
{"accountName", "", "帐号名"}, {"accountPwd", "", "帐号密码"},
                              {"accountStatus", 1, "帐号状态 1-正常帐号 2-白名单 3-灰名单 4-黑名单"},
                              {"appVersion", 0, "APP版本"}, {"channel", "", "渠道"}, -- 内购新加
{"configType", "Main", "配置类型"}, -- 默认配置为Main
{"gameStatus", 1, "游戏状态 1-在线 2-断线"}, {"hardwareCode", "", "硬件识别码v0.7.0"},
                              {"loginTime", 0, "当前登陆时间"}, --
{"regTime", 0, "注册时间"}, {"regIP", "", "注册IP"}, {"isNewPlayer", true, "是否为新玩家"},
                              {"lastLoginIP", "", "上一次登陆IP"}, {"lastLoginTime", 0, "上一次登陆时间"},
                              {"lastExitTime", "", "上一次退出时间"},
                              {"lastGameTime", 0, "最后一次游戏时间"},
                              {"isAudit", false, "是否为审核玩家"},
                              {"isOldIOS", false, "是否为老的IOS玩家"}, {"allGameTime", 0, "所有游戏时间"},
                              {"gameCgi", "", "游戏cgi"}, {"mobile", "", "手机号"}, {"system", "", "操作系统"},
                              {"isCompensate", false, "是否补偿"}, {"isCompensate1", false, "是否补偿"},
                              {"lastWeekGameTime", {}, "上一周游戏时间"}, -- recordTime 记录的时间戳 count 游戏时间
                              {"isEverUploadLocalData", false, "是否已同步本地存档"} -- 短转长链接后需要将已有的用户的本地存档同步到服务器
}

-- 玩家游戏数据
PlayerFields.InitGameData = { -- 已下为与服务器前后端相关的数据
--[[
    {"redeem", 
        {
            {"curIndex", 1  , "当前兑换码索引" } ,
            {"redeemList", {}  , "当前兑换码列表" } ,--兑换Code bonus { type奖励类型 id道具ID count数量 }奖励 receiveTime 接收时间
        }, 
    "兑换码" } ,    
    {"mail", 
        {
            {"curIndex", 1  , "当前邮件索引" } ,
            {"historyMail", {}, "历史邮件, mailId - mailDeleteDate"},
            {"mailList", {}  , "当前邮件列表" } ,--MailID 邮件ID status 状态 mailType 邮件类型 mailSubType 邮件类型 title 标题 content 内容 bonus { type奖励类型 id道具ID count数量 }奖励 receiveTime 接收时间
        }, 
    "邮件" } ,
    {"announcementUpdateTime",0,"玩家获取过的公告更新时间"}, --玩家获取过的公告更新时间
    ]] -- 游戏存档
{"resourceSave", ResourceSave, "资源存档"}, {"storageSave", StorageSave, "仓库存档"},
{"shopSave", ShopSave, "商店存档"}, {"dressMakeSave", DressMakeSave, "制衣存档"},
{"cuttingSave", CuttingSave, "裁剪存档"}, {"npcSave", NPCSave, "顾客量体存档"},
{"dressCollectionSave", DressCollectionSave, "成衣图册存档"}}

return PlayerFields
