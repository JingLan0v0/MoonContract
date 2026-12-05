# 配置升级演练

用 `rehearse` 检查一批真实格式的配置在执行既定变更后是否满足新契约。示例把 `timeoutSeconds` 改为 `timeout_s`，把上限从 120 收紧到 60，并为没有地区的记录补 `region=edge`。输入文件不会被修改。

| 样例 | 做什么 | 报告 |
|---|---|---|
| `rehearse-ready.json` | 对两条已有配置执行改名和补默认值 | 2/2 就绪。原有 `region=core` 保留。退出 0。 |
| `rehearse-blocked.json` | 排查旧数据越界、目标字段已存在及旧字段缺失 | 1/4 就绪。逐条区分新契约拒绝、改名冲突与旧契约拒绝。退出 1。 |

从仓库根目录构建 `moon build cmd/main --target js --release --deny-warn`，再运行 `node _build/js/release/build/cmd/main/main.js examples/rehearse-blocked.json`。生产接入可用退出码阻断部署，并按报告的零起始记录索引定位原配置。

请求由 `source`、`target`、`migration` 和 `records` 构成。每批最多 256 条。迁移显式指定一对一字段改名和补默认值，在副本上执行，再逐条校验。已有值不会被默认值覆盖。结果只说明输入批次是否就绪。

## 与 EvoWitness 的范围

[EvoWitness](https://github.com/CJR-ai-nb/evowitness) 已覆盖契约静态兼容性比较、反例和迁移步骤建议。MoonContract 的早期 `compare` 与其中的静态能力有重叠，本轮保留它以兼容现有调用。本轮交付聚焦于执行用户明确给出的迁移规则、检测对已有值的覆盖冲突，并输出每条输入记录的演练结果。该模式可在静态分析通过后用作部署前的第二道检查。此次实现复用了 MoonContract 已有的契约验证器。
