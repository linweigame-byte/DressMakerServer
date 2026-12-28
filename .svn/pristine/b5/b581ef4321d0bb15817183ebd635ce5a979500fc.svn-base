#!/bin/bash
PROJECT_PATH=$(cd `dirname $0`;pwd)$"/Server/Config"
echo $PROJECT_PATH
echo $1 $2 $3
#./run.sh start 0 1
## 启动
start() 
{
	if [ -z $2 ] && [ -z $3 ] 
	then
		echo "使用说明："
		echo "输入一个单个服务器ID，开启指定ID服务器 如./run.sh 5"
		echo "输入两个服务器ID，开启两个ID区间所有的服务器ID 如 ./run.sh 1 6"
		ps -aux | grep "skynet"
	else
		if [ -z $3 ] 
		then
			echo $PROJECT_PATH/config_$2
			./skynet $PROJECT_PATH/config_$2
			echo -n "服务器 "$2"开启"
		else
		
			for i in $(seq $2 $3)
			do
					./skynet $PROJECT_PATH/config_$i &
					echo "开启服务器 "config_$i
					sleep 3s
			done	
			echo -n "服务器全部开启"
		fi
	fi
}

## 停止
stop() 
{
	for pid in `pgrep skynet`;
	do
		pInfo=$(ps -ef | grep $pid | grep -v grep)
		if [[ ${pInfo} == *$PROJECT_PATH/config_$2* ]]
		then
			echo  "成功删除" $PROJECT_PATH/config_$2 进程ID $pid
			kill -s 12 $pid
			sleep 1
		else
			continue
		fi
	done
}


## 根据命令来处理
case $1 in
	start)		start ${1} ${2} ${3} ;;
	stop)		stop ${1} ${2} ${3} ;;
	restart1)	stop ${1} ${2} ${3} ; start ${1} ${2} ${3} ;;
esac
