# k-observe-prometheus

K0827 · 指标文本暴露 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

生成 Prometheus 0.0.4 单族文本，支持带毫秒时间戳的整数 gauge、counter 及按秒展示的累计直方图，校验标签、UTF-8、累计值和总字节预算。接管单一已连接 HTTP/1.1 套接字响应 GET /metrics。调用方管理族名唯一性，未支持并发抓取、TLS、OpenMetrics 或完整 HTTP 解析。 新增 K3s 十个指标族的单写入者注册表，按标签分组并发布完整抓取正文。 支持 API Server 自动重载指标的定向读取和轮询判定，忽略无关族，未覆盖完整 expfmt。

## 使用与验证

在消费项目运行 `k add kense-labs/k-observe-prometheus` 和 `k lock`，然后在源码中使用 `import observe_prometheus;`。

[实现](observe_prometheus.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

五种指标名、四种标签、两种类型、三档值与三档空间，另枚举双桶和总数各 0–3，逐字节核对结果及拒绝后原值。回环测试标签转义、秒数精度、分段读取和连接关闭。 保留 424 项，新增 7 个耗时族×15 桶×3 个相邻纳秒、60 个后端状态及删除组合、32 个计数及耗时溢出组合与 11 个有符号时间案例。边界 841、842。未证明任意标签或并发。 新增 100 个时间、计数、首次标记及顺序组合，54 个双字段变化与超时边界组合。两组边界 995、996。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
