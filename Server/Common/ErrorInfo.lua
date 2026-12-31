local ErrorInfo = {}

ErrorInfo.Suc = 0 -- 成功
ErrorInfo.ErrorCode = {
    Empty = 1, -- 空

    -- 系统错误 100 -999
    InnerError = 100, -- 内部错误
    ErrRequestParam = 101, -- 错误的请求参数
    NoExistCfg = 102, -- 不存在游戏配置
    NoExistInterface = 103, -- 不存在该接口
    NoExistAdmin = 104, -- 不存在管理员 
    NoCenterServer = 105, -- 非中心服务器
    ServiceOffline = 106, -- 服务已下线
    NoExistServer = 107, -- 不存在该服务器
    PingTimeOut = 108, -- PING超时
    MsgTypeError = 109, -- 消息类型错误
    IPBlackList = 110, -- IP已经加入黑名单 
    RequestMsgTooFast = 111, -- 请求消息速度过快
    NoUnlockFunc = 112, -- 未解锁该功能
    CacheCreateAccountError = 113, -- 缓存创建帐号错误
    AccountBlackList = 114, -- 账号已经加入黑名单

    -- 路由服 1000 - 1099
    NoExistPlatformType = 1000, -- 不存在的平台类型
    StopServer = 1001, -- 停服维护
    ForbidUserLogin = 1002, -- 禁止用户登陆
    TokenCountNotEnough = 1003, -- 令牌桶数理不足
    GetGateUrlFailed = 1004, -- 获取游戏服地址失败
    AccountOccupy = 1005, -- 账号在其他地方登录
    SameServID = 1006, -- 相同的服务器ID
    ServCountLimit = 1007, -- 一个服务器仅允许拥有三个账号
    ServIDNotExist = 1008, -- 不存在该服务器ID
    ServListFailed = 1009, -- 服务器列表请求失败
    ServSwtichFailed = 1010, -- 账号切换失败

    -- 游戏服 2000+
    ForbidUserReg = 2000, -- 禁止用户注册
    NoExistSocketId = 2001, -- 不存在socketId
    NoExistUser = 2002, -- 未找到指定用户
    VerifyTokenFailed = 2003, -- 验证Token失败
    NoExistPreLogin = 2004, -- 不存在预登陆信息
    UserOffline = 2005, -- 用户下线
    UserPlaying = 2006, -- 用户游戏中
    AlreadyCreateAccount = 2007, -- 该设备已经注册过帐号
    NoRight = 2052, -- 没有权限

    -- 商店
    ProductLocked = 2101, -- 商品未解锁
    CoinNotEnough = 2102, -- 金币不足

    -- 仓库
    FabricNotEnough = 2104, -- 布料不存在或剩余长度不足

    -- 制衣
    DesignAlreadyExist = 2201, -- 当前设计已确认
    StyleLocked = 2202, -- 款式未解锁
    QuestMismatch = 2203, -- 当前委托不存在或顾客已变更
    NPCNotMeasured = 2204, -- 尚未确认顾客三围

    -- 裁剪
    DesignNotExist = 2301,
    DesignMismatch = 2302,
    PanelNotExist = 2303,
    PanelAlreadyCut = 2304,
    PanelNotCut = 2305,
    PanelAlreadyPlaced = 2306,
    CutoutMismatch = 2307,
    PanelNotPlaced = 2308,

    -- 成衣图册
    DressNotExist = 2401,
    DressNameEmpty = 2402
}

-- 消息提示
ErrorInfo.ErrorMsg = {}
ErrorInfo.ErrorMsg[ErrorInfo.Suc] = "成功"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.Empty] = ""
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.InnerError] = "数据异常"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.ErrRequestParam] = "错误的请求参数"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoExistCfg] = "不存在游戏配置"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoExistInterface] = "不存在该接口"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoExistAdmin] = "不存在管理员"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoCenterServer] = "非中心服务器"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.ServiceOffline] = "服务已下线"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoExistServer] = "不存在该服务器"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.PingTimeOut] = "PING超时"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.MsgTypeError] = "消息类型错误"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.IPBlackList] = "IP已经加入黑名单"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.RequestMsgTooFast] = "请求消息速度过快"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoUnlockFunc] = "未解锁该功能"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.CacheCreateAccountError] = "缓存创建帐号错误"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.AccountBlackList] = "账号已经加入黑名单"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoExistPlatformType] = "不存在的平台类型"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.StopServer] = "停服维护"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.ForbidUserLogin] = "禁止用户登陆"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.TokenCountNotEnough] = "令牌桶数理不足"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.AccountOccupy] = "账号在其他地方登录"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.SameServID] = "相同的服务器ID"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.ServCountLimit] = "一个服务器仅允许拥有三个账号"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.ServIDNotExist] = "不存在该服务器ID"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.ServListFailed] = "服务器列表请求失败"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.ServSwtichFailed] = "账号切换失败"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.GetGateUrlFailed] = "获取游戏服地址失败"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.ForbidUserReg] = "禁止用户注册"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoExistSocketId] = "不存在socketId"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoExistUser] = "未找到指定用户"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.VerifyTokenFailed] = "验证Token失败"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoExistPreLogin] = "不存在预登陆信息"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.UserOffline] = "用户下线"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.UserPlaying] = "用户游戏中"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.AlreadyCreateAccount] = "该设备已经注册过帐号"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NoRight] = "没有权限"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.ProductLocked] = "商品尚未解锁"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.CoinNotEnough] = "金币不足"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.FabricNotEnough] = "布料不存在或剩余长度不足"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.DesignAlreadyExist] = "当前设计已确认，请先重新设计"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.StyleLocked] = "款式尚未解锁"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.QuestMismatch] = "当前委托已变更，请重新选择顾客"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.NPCNotMeasured] = "请先确认顾客三围"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.DesignNotExist] = "请先确认服装设计"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.DesignMismatch] = "当前设计已变更"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.PanelNotExist] = "当前设计中找不到该裁片"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.PanelAlreadyCut] = "裁片已裁剪，请勿重复提交"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.PanelNotCut] = "该纸样尚未裁剪"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.PanelAlreadyPlaced] = "请先从人台取下衣片"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.CutoutMismatch] = "裁剪记录已变更，请重新选择衣片"

ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.PanelNotPlaced] = "请先将接缝所需的衣片放到人台上"

ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.DressNotExist] = "未找到这件作品"
ErrorInfo.ErrorMsg[ErrorInfo.ErrorCode.DressNameEmpty] = "请输入作品名称"

return ErrorInfo
