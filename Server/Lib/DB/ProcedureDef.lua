local skynet = require "skynet"
local oo = require "Class"

local ProcedureDef = {}

ProcedureDef.sqlUserLogin = 
[[
    CREATE PROCEDURE UserLogin
    (IN name VARCHAR(30))
    BEGIN
        SELECT student_score FROM tb_students_score
        WHERE student_name=name;
    END 
]]

return ProcedureDef