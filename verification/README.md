# 有限域契约验证

- 实现提交 `3eef15c730300579452cc1ff5c57c231abc7c28d`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为生成 Prometheus 0.0.4 单族文本，支持带毫秒时间戳的整数 gauge、counter 及按秒展示的累计直方图，校验标签、UTF-8、累计值和总字节预算。接管单一已连接 HTTP/1.1 套接字响应 GET /metrics。调用方管理族名唯一性，未支持并发抓取、TLS、OpenMetrics 或完整 HTTP 解析。
- [独立判据及枚举](model.k) 生成 424 个观察值，期望为真的有 60 个，为假的有 364 个。
- 输入边界为五种指标名、四种标签、两种类型、三档值与三档空间，另枚举双桶和总数各 0–3，逐字节核对结果及拒绝后原值。回环测试标签转义、秒数精度、分段读取和连接关闭。
- 契约文件 SHA-256 为 `b4df0d6bb08d9922c0e67a2ea4bd05057640cf2023cc52b167fae207efb221ae`。

## 结果

```text
states: 847 generated, 424 distinct, 0 left on queue, depth 2
actions (times enabled): Done=423 Evaluate=423
VERDICT: PASS
states: 849 generated, 425 distinct, 0 left on queue, depth 2
actions (times enabled): Done=424 Evaluate=424
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `buf.len > limit - out.len` 改为 `buf.len >= limit - out.len` 后，第 1 号观察值出现反例。预期 1，实际 0，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
