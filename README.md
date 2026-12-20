# k-observe-prometheus

K0827 · 指标文本暴露 · **v0.2.0** · K `>=0.8.5` · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

生成 Prometheus 0.0.4 单族文本，支持带毫秒时间戳的整数 gauge、counter 及按秒展示的累计直方图，校验标签、UTF-8、累计值和总字节预算。接管单一已连接 HTTP/1.1 套接字响应 GET /metrics。调用方管理族名唯一性，未支持并发抓取、TLS、OpenMetrics 或完整 HTTP 解析。 新增 K3s 十个指标族的单写入者注册表，按标签分组并发布完整抓取正文。 支持 API Server 自动重载指标的定向读取和轮询判定，忽略无关族，未覆盖完整 expfmt。

## 架构与安装

根门面 [`observe_prometheus.k`](observe_prometheus.k) 暴露公开类型与 API，核心实现隔离在 [`internal/`](internal/) 目录。

在消费项目运行以下命令安装并锁定兼容版本，随后在源码中 `import observe_prometheus;`：

```sh
k add kense-labs/k-observe-prometheus --version "^0.2.0"
k lock
k audit
```

## 本地验证与版本演进

[实现](observe_prometheus.k) · [端到端测试](tests/e2e.k) · [形式化验证与反例](verification/README.md) · [变更日志](CHANGELOG.md)

```sh
k task ci
# 或分步执行：
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
k publish --dry-run
```

验证域：五种指标名、四种标签、两种类型、三档值与三档空间，另枚举双桶和总数各 0–3，逐字节核对结果及拒绝后原值。回环测试标签转义、秒数精度、分段读取和连接关闭。 保留 424 项，新增 7 个耗时族×15 桶×3 个相邻纳秒、60 个后端状态及删除组合、32 个计数及耗时溢出组合与 11 个有符号时间案例。边界 841、842。未证明任意标签或并发。 新增 100 个时间、计数、首次标记及顺序组合，54 个双字段变化与超时边界组合。两组边界 995、996。

[设计](DESIGN.md)、[接口草案](API.md)与[验收规划](ACCEPTANCE.md)保留立项约定；版本演进遵循 [SemVer 2.0.0](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。
