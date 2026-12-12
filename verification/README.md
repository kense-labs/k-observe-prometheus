# 有限域契约验证

- 实现提交 `02b5c2ef5a475905077c0e0217af4a06eee16566`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为生成 Prometheus 0.0.4 单族文本，支持带毫秒时间戳的整数 gauge、counter 及按秒展示的累计直方图，校验标签、UTF-8、累计值和总字节预算。接管单一已连接 HTTP/1.1 套接字响应 GET /metrics。调用方管理族名唯一性，未支持并发抓取、TLS、OpenMetrics 或完整 HTTP 解析。 新增 K3s 十个指标族的单写入者注册表，按标签分组并发布完整抓取正文。 支持 API Server 自动重载指标的定向读取和轮询判定，忽略无关族，未覆盖完整 expfmt。
- [独立判据及枚举](model.k) 生成 996 个观察值，期望为真的有 448 个，为假的有 548 个。
- 输入边界为五种指标名、四种标签、两种类型、三档值与三档空间，另枚举双桶和总数各 0–3，逐字节核对结果及拒绝后原值。回环测试标签转义、秒数精度、分段读取和连接关闭。 保留 424 项，新增 7 个耗时族×15 桶×3 个相邻纳秒、60 个后端状态及删除组合、32 个计数及耗时溢出组合与 11 个有符号时间案例。边界 841、842。未证明任意标签或并发。 新增 100 个时间、计数、首次标记及顺序组合，54 个双字段变化与超时边界组合。两组边界 995、996。
- 契约文件 SHA-256 为 `631e7fa462e86b63a1c3a2236d23c7a4c62e6c3bbbd60ce557a76cb52c6b9818`。

## 结果

```text
states: 1991 generated, 996 distinct, 0 left on queue, depth 2
actions (times enabled): Done=995 Evaluate=995
VERDICT: PASS
states: 1993 generated, 997 distinct, 0 left on queue, depth 2
actions (times enabled): Done=996 Evaluate=996
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `candidate.successes <= baseline.successes` 改为 `candidate.successes < baseline.successes` 后，第 985 号观察值出现反例。预期 0，实际 1，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
