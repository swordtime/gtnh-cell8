# Cell8 · GTNH 物品元件与 TFFT 分区

适用于 GTNH 2.9.2 的 OpenComputers / OpenOS。一次读取 AE 库存，按数量排序并保存名单。物品最多分给 8 片元件，每片 63 种。流体按每台 TFFT 25 种分组，通过 ME 流体存储总线写入过滤标记。

## 首次安装或从 v2 升级

退出 Cell8，在 OpenOS 终端粘贴这一整行。电脑需要因特网卡，服务器需要允许访问 GitHub Raw。

```sh
wget -f https://raw.githubusercontent.com/swordtime/gtnh-cell8/main/cell8.lua /tmp/c8setup.lua && /tmp/c8setup install
```

程序装到 `/home/cell8.lua`。旧脚本有变化时自动备份到 `/home/cell8.lua.bak`，重名时依次加 `.1`、`.2`。看到安装成功后输入 `/home/cell8` 启动。无法联网时可以[下载脚本](https://raw.githubusercontent.com/swordtime/gtnh-cell8/main/cell8.lua)，备份原文件后手动放到 `/home`。

## 以后更新

在 `/home` 下执行以下命令即可更新到本仓库 main 分支的版本。

```sh
cell8 update
```

在其他目录可以输入 `/home/cell8 update`。用 `cell8 version` 查看版本。更新程序会检查版本、结束标记、Lua 语法和写入内容，保留已有名单和进度。

## v3 全表扫描

- v3.0.2 起，TFFT 和流体元件会排除普通水（注册名 `water`），保留盐水、蒸馏水等流体。尚未开始写入的旧名单会自动顺延，无需归档重扫。已有写入进度的批次保留原分组，禁止再写入含普通水的组。

- v3.0.1 先读取 ME 物品全表，再与铁锭和 23 种 GT 粉末的单查结果核对。发现缺项后自动补查同类物品，必要时再取一次全表并逐项核实。相同物品不累加。大网络推荐创造内存。
- 用 `cell8 audit` 只读预览实时前十名。用 `cell8` 打开界面，点「扫描 AE 库存」生成名单。
- v3 沿用全表试用版的 `/home/cell8full-item`。保留 v2 的 `/home/cell8-item`，不沿用可能漏项的旧排名和完成记录。原有 TFFT 和流体元件进度不变。

## 第一次使用

1. 用适配器接入一个 ME 接口或控制器。物品模式另接元件工作台，复制模式选 `clear`。流体模式用 MFU 或适配器连接流体存储总线，写满 25 种需至少一张容量卡。
2. 选择「物品元件」或「TFFT 流体」，点击「扫描 AE 库存」。切换元件或总线时沿用同一份排名。
3. 核对组号和目标，点击「写入」并确认。程序会替换旧标记，清除剩余配置格并回读核对。**不会搬运或清空实际库存。** 写入时不要换片，编辑总线前请暂停外部进液。

详见[接线、续写和命令说明](使用说明.md)。已通过 Lua 5.2、5.3 模拟测试，首次使用建议先拿一片元件或一条总线做实机核对。

![TFFT 流体分组界面，模拟库存](预览/tfft80.png)
