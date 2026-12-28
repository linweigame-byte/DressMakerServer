#!/bin/bash
ps -ef |grep skynet |awk '{print $2}'|xargs kill -9

echo "执行的文件名：$0";
echo "第一个参数为：$1";
echo "第二个参数为：$2";

for i in $(seq $1 $2)
do
    echo $i;
    ./skynet server/ServerCfg/config_$i &
done



