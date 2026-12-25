# Cell8 · GTNH 物品元件与 TFFT 分区

适用于 GTNH 2.9.2 的 OpenComputers / OpenOS。一次读取 AE 库存，按数量排序并保存名单。物品最多分给 8 片元件，每片 63 种。流体按每台 TFFT 25 种分组，通过 ME 流体存储总线写入过滤标记。

## 用因特网卡安装

在 OpenOS 终端逐行执行。游戏内只需要一个 Lua 文件。

```sh
cd /home
wget https://raw.githubusercontent.com/swordtime/gtnh-cell8/main/cell8.lua cell8.lua
cell8
```

如果已安装旧版，先退出程序。确认不需要保留对旧脚本的个人修改后，可以在 `/home` 下运行以下命令更新。已有的名单和进度目录会保留。

```sh
wget -f https://raw.githubusercontent.com/swordtime/gtnh-cell8/main/cell8.lua cell8.lua
```

服务器需要允许 OC 发出 HTTPS 请求并能访问 GitHub Raw。也可以在电脑上[下载脚本](https://raw.githubusercontent.com/swordtime/gtnh-cell8/main/cell8.lua)，拖入游戏中打开的 OC 屏幕。

## 第一次使用

1. 用适配器接入一个 ME 接口或控制器。物品模式另接元件工作台，复制模式选 `clear`。流体模式用 MFU 或适配器连接流体存储总线，写满 25 种需至少一张容量卡。
2. 选择「物品元件」或「TFFT 流体」，点击「扫描 AE 库存」。切换元件或总线时沿用同一份排名。
3. 核对组号和目标，点击「写入」并确认。程序会替换旧标记，清除剩余配置格并回读核对。**不会搬运或清空实际库存。** 写入时不要换片，编辑总线前请暂停外部进液。

详见[接线、续写和命令说明](使用说明.md)。已通过 Lua 5.2、5.3 模拟测试，首次使用建议先拿一片元件或一条总线做实机核对。

![TFFT 流体分组界面，模拟库存](预览/tfft80.png)
