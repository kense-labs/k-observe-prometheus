import std;
import observe_prometheus from "..";
import net;
fn main() {
    let labels = [observe_prometheus::Label { "name", "server" }, observe_prometheus::Label { "status", "ok" }];
    let bounds = [1000, 2000]; let counts = [1, 3]; var text = str("");
    assert(observe_prometheus::histogram("dial_seconds", labels, bounds, counts, 4, 5001001, -1, 4096, text) == 0);
    assert(contains(text, 10) && find(text, "dial_seconds_bucket{name=\"server\",status=\"ok\",le=\"0.001\"} 1\n") >= 0);
    assert(find(text, "le=\"+Inf\"} 4\n") >= 0 && find(text, "} 5.001001\n") >= 0);
    let escaped = [observe_prometheus::Label { "x", "a\"b\\c\nd" }];
    assert(observe_prometheus::expose_metrics("current", escaped, -2, false, 42, 4096, text) == 0 && ends_with(text, "current{x=\"a\\\"b\\\\c\\nd\"} -2 42\n"));
    let before = str(text); let bad = [3, 1]; assert(observe_prometheus::histogram("dial_seconds", labels, bounds, bad, 4, 0, 0, 4096, text) == 2 && text[..] == before[..]);
    let l = net::listen_tcp("127.0.0.1", 0); assert(l > 0); defer net::close(l);
    let fd = net::connect_tcp("127.0.0.1", net::local_port(l), 1000); assert(fd > 0); defer net::close(fd);
    let peer = net::accept(l, 1000); assert(peer > 0 && net::set_timeout(fd, 1000, 1000));
    assert(net::write_all(fd, "GET /metrics HTTP/1.1\r\nHost: localhost\r\n\r\n"));
    assert(observe_prometheus::serve_metrics(peer, 1000, text) == 0);
    var r = str(""); loop { let n = net::read(fd, r, 128); assert(n >= 0); if n == 0 { break; } }
    assert(starts_with(r, "HTTP/1.1 200") && ends_with(r, text));
    var registry = observe_prometheus::Registry { .. };
    assert(!observe_prometheus::observe(registry, 0, "", true, 1));
    assert(!observe_prometheus::observe(registry, 1, "wrong", false, 1));
    assert(!observe_prometheus::observe(registry, 7, "", false, 1));
    assert(!observe_prometheus::observe(registry, 1, "", false, -1) && registry.durations.len == 0);
    for i in 50000 { assert(observe_prometheus::observe(registry, 0, "lb", i % 2 == 1, 1000000 + i % 2)); }
    assert(registry.durations.len == 2 && registry.durations[0].total == 25000 && registry.durations[1].total == 25000);
    assert(registry.durations[0].counts[0] == 25000 && registry.durations[1].counts[0] == 0);
    assert(observe_prometheus::backend(registry, "lb", "node", 7, 1));
    assert(!observe_prometheus::backend(registry, "lb", "node", 8, 3));
    assert(observe_prometheus::certificate(registry, "CN=a", "server", -1250000000));
    var reg2 = observe_prometheus::Registry { .. }; var open2 = str("");
    assert(observe_prometheus::observe(reg2, 1, "", true, 100) && observe_prometheus::gather(reg2, 4194304, open2) == 0);
    assert(observe_prometheus::expose_metrics("emoji", [observe_prometheus::Label { "k", "😀" }], 1, false, 1, 4096, text) == 0);
    var open = str(""); assert(observe_prometheus::gather(registry, 4194304, open) == 0);
    assert(find(open, "k3s_certificate_expiration_seconds{subject=\"CN=a\",usages=\"server\"} -1.25\n") >= 0);
    var saved = str("unchanged"); assert(observe_prometheus::gather(registry, open.len - 1, saved) == 3 && saved == "unchanged");
    assert(observe_prometheus::gather(registry, open.len, saved) == 0 && saved == open);
    assert(observe_prometheus::backend(registry, "lb", "node", 5, 2));
    assert(observe_prometheus::certificate(registry, "CN=a", "server", 1000));
    assert(observe_prometheus::remove_backend(registry, "lb", "node") && !observe_prometheus::remove_backend(registry, "lb", "node"));
    assert(observe_prometheus::gather(registry, 4194304, saved) == 0 && find(saved, "loadbalancer_server_") < 0);
    for i in 126 { assert(observe_prometheus::observe(registry, 0, str("node", i), false, 0)); }
    assert(!observe_prometheus::observe(registry, 0, "extra", false, 0) && registry.durations.len == 128);
    assert(observe_prometheus::observe(registry, 0, "lb", true, 0) && registry.durations[1].total == 25001);
    let gauge = "apiserver_encryption_config_controller_automatic_reload_last_timestamp_seconds";
    let total = "apiserver_encryption_config_controller_automatic_reloads_total";
    var data = str("# HELP other unrelated\nother 5\n# TYPE ", gauge, " gauge\n", gauge, "{status=\"failure\"} 1.001e+02\n", gauge, "{status=\"success\"} 80\n");
    data.append(str("# TYPE ", total, " counter\n", total, "{status=\"success\",server=\"a\"} 2\n", total, "{status=\"failure\"} 5\n", total, "{id=\"b,\\\"中\\n\", status = \"success\"} 7 999\n"));
    var result = observe_prometheus::Reload { .. };
    assert(observe_prometheus::reload_metrics(data, false, 100, result) == 0);
    assert(result.updated == 100 && result.successes == 7);
    assert(observe_prometheus::reload_metrics(data, false, 99, result) == 8);
    let bad = [" -1\n", " 1e999\n", " 9223372036854775808\n", " 2", "{status=\"x\\q\"} 1\n", "{status=\"success\"} 1 2 3\n", "{x=\"unfinished} 7\n", "{x=\"a\",x=\"b\"} 2\n", " 2.1.2\n"];
    for row in bad {
        assert(observe_prometheus::reload_metrics(str(data, total, row), false, 100, result) == 4);
        assert(result.updated == 100 && result.successes == 7);
    }
    assert(observe_prometheus::reload_metrics(str("# TYPE ", total, " gauge\n", total, " 1\n"), true, 100, result) == 4);
    assert(observe_prometheus::reload_metrics(str(gauge, " 7\n"), true, 100, result) == 4);
    assert(observe_prometheus::reload_metrics("other 1\n", true, 100, result) == 0);
    assert(result.updated == 0 && result.successes == 0);
    let baseline = observe_prometheus::Reload { 99, 6 };
    assert(observe_prometheus::poll_reload("", 100, 0, baseline, result) == 9);
    assert(observe_prometheus::poll_reload(data, 99, 5000, baseline, result) == 8);
    assert(observe_prometheus::poll_reload(data, 100, 120000, baseline, result) == 10);
    assert(result.updated == 0 && result.successes == 0);
    assert(observe_prometheus::poll_reload(data, 100, 119999, baseline, result) == 0);
    assert(result.updated == 100 && result.successes == 7);
    print("E2E OK");
}
