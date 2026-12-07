# 本地优化验证记录

> This file records the local stage before upload. The subsequent publication is recorded in [acceptance evidence](acceptance.md).

记录日期为 2026-12-07。

## 基线与当前候选

远端 main 基线为 10ee4a9d8cc74a24e51996cef87195f27e7b1c77。本轮代码提交为 3fa1e0a9a1f6f73a37ba33cb2b4789b69958a5b9。
本地候选版本为 0.1.47。GitHub 和 Mooncakes 中的上一已发布版本为 0.1.46。
本轮交付仅含本地提交、测量、测试和离线发布预检。

## 改动

对至少 8 个字段或 8 个选项的重映射表按已知数量预分配容量，减少逐步扩容。小表继续采用原有构建路径。

## 测量

在同一个 Node.js 进程中加载两份 Release 产物。输入和准备步骤相同，预热 1,000 次后进行 31 批交替顺序采样。计时覆盖 API 操作，JSON 解析等前置步骤位于计时之外。

| 样例 | 基线中位毫秒 | 候选中位毫秒 | 变化 |
| --- | --- | --- | --- |
| prepare-remaps-0-0 | 0.003661 | 0.003573 | -2.40% |
| prepare-remaps-2-1 | 0.005115 | 0.005325 | +4.11% |
| prepare-remaps-8-4 | 0.010451 | 0.009180 | -12.16% |
| prepare-remaps-32-16 | 0.052471 | 0.037283 | -28.95% |
| prepare-remaps-64-32 | 0.181114 | 0.116907 | -35.45% |

使用的 Node.js 版本为 v24.14.0，CPU 为 Intel(R) Core(TM) i9-14900HX。
共完成 165 组基线与候选结果对照，结果一致。性能收益仅适用于这里列出的输入。
短操作的批间抖动较大，保留了全部原始样本。小样例的单次中位数变化不作为速度收益或通用吞吐承诺。

## 本轮实际执行

Debug 和 Release 各 19 项单元测试及 21 份命令行样例通过。新增的预编译重映射测试验证调用方修改规则后，计划结果仍然独立。

moon fmt --check、moon check、moon info、完整验证脚本和包构建均已执行。生成的公共 API 签名与基线相同。
发布前源码归档的 48 个文件与代码提交逐项一致，解包后的验证通过。
该代码归档 SHA-256 为 9dbf30997107336dec139e23919d32c3c29a3278d1a22f3f46e8ab7c265eab5d。此处绑定的是上述代码提交，后续纯记录提交会生成不同的本地包校验值。

## 环境问题与恢复

Git 网络克隆遇到证书凭据和连接重置问题。隔离副本由缓存 Git 对象创建，每个 HEAD 均与实时 GitHub main 的完整 SHA 核对一致。
MoonJMES 官方向量下载受到网络限制后，使用既有缓存中的 15 个文件重新执行本轮测试。每个文件的 SHA-256 均按仓库固定清单验证。
MoonTestShard 目录别名测试首次遇到 Windows EPERM。提权重试曾因自动审批额度限制未能执行，审批恢复后重新执行并通过。

## 复现与证据

本轮根目录为 C:\Users\XJY\Desktop\MoonBit现有项目\优化验证-20261207-184205。
在本轮根目录执行 node measure.mjs MoonContract 可重新测量。
执行 python -X utf8 local_verify.py MoonContract 可重新验证，目录别名测试需要允许本机创建目录联接。
原始采样与输入哈希位于 evidence/MoonContract-benchmark.json，输入文本位于 evidence/inputs，命令日志位于 evidence/MoonContract。
检查远端状态的记录位于 evidence/remote-state.json。
