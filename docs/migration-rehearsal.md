# 配置升级演练

用 `rehearse` 检查一批真实格式的配置在执行既定变更后是否满足新契约。示例把 `timeoutSeconds` 改为 `timeout_s`，把上限从 120 收紧到 60，并为没有地区的记录补 `region=edge`。输入文件不会被修改。

| 样例 | 做什么 | 报告 |
|---|---|---|
| `rehearse-ready.json` | 对两条已有配置执行改名和补默认值 | 2/2 就绪。原有 `region=core` 保留。退出 0。 |
| `rehearse-blocked.json` | 排查旧数据越界、目标字段已存在及旧字段缺失 | 1/4 就绪。逐条区分新契约拒绝、改名冲突与旧契约拒绝。退出 1。 |
| `rehearse-retired-field.json` | 从两条旧配置移除退役的 `legacyTracing`，同时改名并填默认值 | 2/2 就绪。清空 `drop` 再试，保留旧字段的记录会被关闭额外字段的新契约拒绝。 |
| `rehearse-ci-diagnostics.json` | 在 CI 报告中省略成功转换后的配置值 | 仍按同样的规则演练。1/4 就绪，保留失败分类，成功项的 `details` 为 `null`，退出 1。 |
| `rehearse-remap-enum.json` | 改名同时转换旧值，报告仍无对应规则的旧值 | `fast` 映射为 `balanced`，`balanced` 映射为 `quiet`。3/4 就绪，退出 1。 |
| `rehearse-scale-integer.json` | 改名并将秒换为毫秒，保留目标单位的默认值 | 正、负和零按比例换算。4/5 就绪，越界项由新契约拒绝。 |
| `rehearse-divide-integer.json` | 将毫秒转成整数秒，识别无法整除的旧值 | 4/7 就绪。正负余数均返回 `inexact_division`，整除后越界仍由目标契约拒绝。 |
| `rehearse-nullable.json` | 区分缓存超时的显式禁用、数值和缺省值 | 3/5 就绪。`null` 保留，30,000 ms 换成 30 s，缺席项填 15 s。 |
| `rehearse-replace-null.json` | 收紧重试延时字段的契约，将旧空值改成目标单位的 10 s | 4/6 就绪。缺席项仍填 15 s，数值项仍按原单位换算。 |
| `rehearse-null-choice.json` | 将旧告警路由的 `inherit` 转成继承团队策略的 `null` | 5/6 就绪。已有的空值仍按 `replace_null` 处理，未转换的旧 `sms` 被目标契约拒绝。 |
| `rehearse-reused-field-name.json` | 将 `service` 改名为 `service_name`，同时显式退役同名旧值 | 2/5 就绪。缺少主字段的记录仍被目标契约拦截。 |
| `rehearse-open-drop.json` | 从允许额外字段的旧配置显式移除 `legacyTrace`，再校验关闭额外字段的新契约 | 3/5 就绪。未列入规则的 `owner` 仍由新契约拦截。 |
| `rehearse-open-rename.json` | 把旧配置中的额外字段 `datacenter` 迁移到新契约声明的 `region` | 2/6 就绪。未知地区、目标同名值、非法旧 ID 和非字符串值均被报告。 |
| `rehearse-dual-write.json` | 对滚动升级期间同时写出的旧字段和新字段做一致性检查 | 3/6 就绪。只合并换算后一致且符合新契约的值。 |
| `rehearse-legacy-aliases.json` | 将毫秒和秒两代旧字段统一迁到新字段 `ttlSeconds` | 5/8 就绪。不同值、非整除值和越界值均被拦截。 |
| `rehearse-validation-only.json` | 规则为空时直接用旧记录检查新契约，并生成 CI 诊断 | 1/5 就绪。保留源校验、目标校验和失败字段。 |
| `rehearse-sparse-diagnostics.json` | 对新旧格式混合的批次执行诊断，直接校验无需转换的记录 | 6/9 就绪。仍会执行需要的换算、替换空值、补默认值和移除旧字段。 |

从仓库根目录构建 `moon build cmd/main --target js --release --deny-warn`，再运行 `node _build/js/release/build/cmd/main/main.js examples/rehearse-blocked.json`。生产接入可用退出码阻断部署，并按报告的零起始记录索引定位原配置。

请求由 `source`、`target`、`migration` 和 `records` 构成。每批最多 256 条。迁移在副本上执行字段改名、显式移除和补默认值，再逐条校验。可选的 `drop` 数组最多 64 项，可填写旧契约声明的退役字段。旧契约设置 `open: true` 时，也可以逐个填写要移除的额外字段名。目标契约已经移除该字段，或该名称由另一源字段通过 `rename` 接管。例如 `"rename": {"service": "service_name"}, "drop": ["service_name"]` 会移除旧标签，再保留主字段改名后的值。同一字段不能同时用于改名和移除。旧记录先通过校验，缺席的可选退役字段无需处理。已有值不会被默认值覆盖，未列入规则的额外字段仍会留给新契约校验。

旧契约设置 `open: true` 时，`rename` 也可以指定额外字段作为来源。目标名称必须由新契约声明。已有的两个值如果写入同一目标字段，记录仍会报告改名冲突。数值换算和字符串映射仍要求声明源字段，直接改名后的值由目标契约校验。

## 演练滚动升级中的双写

新旧字段并存时，默认报告改名冲突。可显式设置 `"merge_equal_renames": true`，让同一目标字段的两个值在改名、换算或映射后校验一致时合并。开启该选项时，多个旧字段也可以在 `rename` 中指向同一个新字段。每条记录中实际出现的值都必须在转换后一致且符合目标字段契约。只出现其中一个旧字段时，可以直接使用它转换后的值。

## 迁移字符串选项

可选的 `migration.remap` 按旧字段名指定精确的字符串映射。字段可保留原名或同时改名。示例写法为 `"remap": {"mode": {"fast": "balanced"}}`。最多填写 64 个字段，每个字段 1 至 32 项。每项的键和值分别按旧字段和目标字段校验。目标字段是可空字符串时，可以用 `null` 作为映射结果，例如 `"remap": {"route": {"inherit": null}}`。

每条记录按原始值匹配一次。字符串映射新产生的空值直接进入目标校验。未匹配的原值继续由目标契约校验。默认值直接按目标契约解释。移除和映射不能同时指向同一个源字段。

## 换算整数单位

可选的 `migration.scale` 按旧字段名指定正整数倍率，例如 `"scale": {"offsetSeconds": 1000}`。最多指定 64 个字段。倍率范围为 1 至 1,000,000，源字段和目标字段都必须是整数类型。字段可以同时改名，目标范围由新契约校验。

每个原值精确乘一次。换算后超出目标范围的记录返回 `target_rejected`，不会产生回绕数值。默认值按目标单位提供，未出现在记录中的字段由原有默认值规则处理。

反向换算可用 `migration.divide`，例如 `"divide": {"offsetMilliseconds": 1000}`。除数和字段要求与倍率相同。不能整除时，该条记录返回 `inexact_division`，`details` 给出目标字段名。整除后的结果继续接受新契约校验。同一字段只能指定乘法或除法其中之一。

## 区分显式空值和字段缺席

在字段声明中设置 `"nullable": true` 可接受 `null`。数值换算和字符串映射只作用于对应类型的值。示例中 `null` 表示关闭缓存超时，改名后仍保留这个值。默认值只用于缺席的目标字段，目标声明允许空值时也可以配置 `null` 作为默认值。`required` 仍要求字段出现。若新版本去掉可空选项，兼容性检查会给出带显式空值的反例。

若新契约要求实际值，可按目标字段名显式配置 `"replace_null": {"retry_delay_s": 10}`。该规则在旧记录通过校验后处理改名后的空值。替换值必须是目标契约允许的非空值，并直接使用目标单位。同一个字段可以同时配置 `replace_null` 和 `defaults`，分别处理显式空值与缺席值。

## CI 诊断输出

在请求顶层设置 `"report": "diagnostics"`，报告仍包含批次结果、记录索引、结果类型和失败字段。成功项的 `details` 为 `null`。退出码与默认报告一致。省略 `report` 或设为 `"full"` 会继续输出成功转换的记录，供调用方预览。诊断中仍会显示字段名和冲突目标。仅需要诊断时，如果某条记录的现有字段、缺席字段和空值都不会触发迁移规则，就直接校验该记录，省去构造副本的开销。仍按同样的方式报告源契约和目标契约的违规项。

## 批量复用同一份迁移规则

库调用方可以先执行 `parse_contract` 解析新旧契约，再调用 `prepare_rehearsal(source, target, migration)` 校验规则。得到的计划可对不同批次调用 `plan.run(records)`，每批 1 至 256 条。设置 `diagnostics=true` 可以省略成功值。返回结构和就绪布尔值与一次性 `execute` 相同。规则和默认值在准备时固定，调用方随后修改原规则输入不会影响已准备的计划。完整报告中的 `details` 自持嵌套的 JSON 对象和数组，调用方可以编辑预览结果，输入记录和其他预览行不会随之变化。

## 与 EvoWitness 的范围

[EvoWitness](https://github.com/CJR-ai-nb/evowitness) 已覆盖契约静态兼容性比较、反例和迁移步骤建议。MoonContract 的早期 `compare` 与其中的静态能力有重叠，本轮保留它以兼容现有调用。本轮交付聚焦于执行用户明确给出的迁移规则、检测对已有值的覆盖冲突，并输出每条输入记录的演练结果。该模式可在静态分析通过后用作部署前的第二道检查。此次实现复用了 MoonContract 已有的契约验证器。
