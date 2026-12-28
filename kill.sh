#!/bin/bash
#ps -ef | grep Server/Config/config_$1 | awk '{print $2}' |xargs kill -9

for pid in `pgrep skynet`;
do
    pInfo=$(ps -ef | grep $pid | grep -v grep)
    if [[ ${pInfo} == *Server/Config/config_$1* ]]
    then
        echo  "成功删除" miniserver-$1 进程ID $pid
        kill -s 12 $pid
        sleep 1
    else
        continue
    fi
done


