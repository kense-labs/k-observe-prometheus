# 指标文本暴露接口草案

建议导入名为 `observe_prometheus`。以下为讨论用伪签名，未承诺 K ABI。

```text
expose_metrics(input, options) -> Result
prometheus_diagnostic(error) -> Diagnostic
```

| 契约 | 含义 |
| --- | --- |
| 输入 | 带时间戳事件，首个夹具使用「为指标文本暴露构造最小有效带时间戳事件，调用 expose_metrics。对照组覆盖固定事件流和慢接收端」 |
| 成功 | 返回记录及统计结果，可按[验收用例](ACCEPTANCE.md)复核 |
| 失败 | 保留错误分类和出错上下文。缓冲满时公开拒收或丢弃统计 |
| 生命周期 | 调用方持有输入。跨调用保存的数据须显式复制或转移所有权 |

## K3s 单写入者指标表

Registry 空值可用。用以下接口更新，调用方串行访问，不直接改动字段。对外时间单位为秒，写入时用整数纳秒。标签接受 UTF-8，每项不超过 512 字节。

- backend(r, name, server, state, connections) 同步更新健康状态和连接数。状态 0 到 7，连接数非负。remove_backend 按两个标签删除该对指标。最多 1024 个后端。
- certificate(r, subject, usages, remaining_ns) 写入带符号剩余时间。同一主题和用途替换。最多 1024 种组合。
- observe(r, family, name, failed, elapsed) 写入非负耗时，failed 映射为 error 或 success。族 0 是负载均衡拨号，name 必填。1 到 6 依次表示快照保存、保存本地、保存 S3、快照同步、同步本地、同步 S3，name 为空。最多 128 种直方图标签组合。每族 15 个二倍递增的累计桶，起点为 1 或 8 毫秒。计数或纳秒总数溢出返回 false，拒绝时不改变原值。
- gather(r, limit, out) 输出 Prometheus 文本 0.0.4。同族仅一条 HELP 和 TYPE。单次上限为调用者预算与 4 MiB 中较小者。成功返回 0 并替换 out，预算不足返回 3 并保留旧输出。把结果交给 serve_metrics 处理一次 HTTP/1.1 请求。

未包含进程全局注册、并发写入、TLS、OpenMetrics、自动采集或动态发现。调用方负责事件采集和服务端调度。
