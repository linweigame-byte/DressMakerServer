/*
 Navicat Premium Data Transfer

 Source Server         : 172.16.2.122
 Source Server Type    : MySQL
 Source Server Version : 50731
 Source Host           : 172.16.2.122:3306
 Source Schema         : MiniGame

 Target Server Type    : MySQL
 Target Server Version : 50731
 File Encoding         : 65001

 Date: 27/03/2021 14:41:35
*/

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- ----------------------------
-- Table structure for adinfo
-- ----------------------------
DROP TABLE IF EXISTS `adinfo`;
CREATE TABLE `adinfo`  (
  `firmId` int(10) NOT NULL COMMENT '平台id',
  `ratio` int(10) NOT NULL COMMENT '分成比例 范围 1- 100',
  `todayEcpm` int(10) NULL DEFAULT NULL COMMENT '当前平台的 ecpm  （指广告端当日的千次视频展示获得的收入）',
  `yesterdayEcpm` int(10) NULL DEFAULT NULL COMMENT '昨天的ecpm',
  `recordTime` int(10) NULL DEFAULT NULL COMMENT '最后一次记录时间',
  PRIMARY KEY (`firmId`) USING BTREE
) ENGINE = InnoDB CHARACTER SET = utf8mb4 COLLATE = utf8mb4_general_ci ROW_FORMAT = Dynamic;

-- ----------------------------
-- Table structure for player
-- ----------------------------
DROP TABLE IF EXISTS `player`;
CREATE TABLE `player`  (
  `id` int(11) NOT NULL,
  `data` json NULL,
  PRIMARY KEY (`id`) USING BTREE
) ENGINE = InnoDB CHARACTER SET = utf8mb4 COLLATE = utf8mb4_general_ci ROW_FORMAT = Dynamic;

-- ----------------------------
-- Table structure for rewardcenter
-- ----------------------------
DROP TABLE IF EXISTS `rewardcenter`;
CREATE TABLE `rewardcenter`  (
  `itemId` int(10) NOT NULL COMMENT '道具id',
  `type` int(10) NULL DEFAULT NULL COMMENT '1-种植园 2-养殖场 3-商店',
  `curCount` int(10) NULL DEFAULT NULL COMMENT '今日当前数量',
  `allCount` int(10) NULL DEFAULT NULL COMMENT '每日总的数量'
) ENGINE = InnoDB CHARACTER SET = utf8mb4 COLLATE = utf8mb4_general_ci ROW_FORMAT = Dynamic;

-- ----------------------------
-- Table structure for user
-- ----------------------------
DROP TABLE IF EXISTS `user`;
CREATE TABLE `user`  (
  `id` int(10) NOT NULL,
  `account` char(32) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NULL DEFAULT NULL,
  `pwd` char(32) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NULL DEFAULT NULL,
  `name` char(32) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NULL DEFAULT NULL,
  `token` char(128) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NULL DEFAULT NULL,
  PRIMARY KEY (`id`) USING BTREE
) ENGINE = InnoDB CHARACTER SET = utf8mb4 COLLATE = utf8mb4_general_ci ROW_FORMAT = Dynamic;

SET FOREIGN_KEY_CHECKS = 1;
