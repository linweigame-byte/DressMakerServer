
local DataType ={}
DataType.NetType_Tcp = 1                             --TCP类型
DataType.NetType_WebSocket = 2                --WebSocket类型

DataType.OneDaySec = 86400               --1天的秒数

--用户状态
DataType.UserStatus_Normal = 1          --正常玩家
DataType.UserStatus_White = 2             --白名单
DataType.UserStatus_Grey = 3               --灰名单 
DataType.UserStatus_Black = 4              --黑名单

--登录状态
DataType.LoginStatus_GetToken = 1         --获取token
DataType.LoginStatus_IntoGame = 2         --进入游戏

--玩家数据记录
DataType.RecordType_1 = 1                   --登陆游戏  IP地址 设备码 版本号
DataType.RecordType_2 = 2                   --断线
DataType.RecordType_3 = 3                   --退出游戏 保存玩家数据

--账号类型
DataType.AccountStatus_Normal = 1      --正常玩家
DataType.AccountStatus_White = 2         --白名单
DataType.AccountStatus_Gray = 3           --灰名单
DataType.AccountStatus_Black = 4          --黑名单

return DataType
