import std;
import observe_prometheus from "..";
fn law(index: i64, expected: bool, actual: bool, post: bool) {
    print(index, " ", if expected { 1 } else { 0 }, " ", if actual { 1 } else { 0 }, " ", if post { 1 } else { 0 });
}
fn main() {
    let names = ["dial", "a_0", "3x", "a-b", ""]; let keys = ["status", "__x", "0k", "x"];
    var n = 0;
    for a in 5 { for b in 4 { for mode in 2 { for v in 3 { for room in 3 {
        let labels = [observe_prometheus::Label { keys[b], "ok" }];
        let typ = if mode == 0 { "gauge" } else { "counter" };
        let expected = str("!# TYPE ", names[a], " ", typ, "\n", names[a], "{", keys[b], "=\"ok\"} ", v - 1, " 123\n");
        var out = str("!"); let rc = observe_prometheus::expose_metrics(names[a], labels, v - 1, mode == 1, 123, expected.len + room - 1, out);
        let ok = a < 2 && (b == 0 || b == 3) && (mode == 0 || v != 0) && room > 0;
        law(n, ok, rc == 0, if ok { out[..] == expected[..] } else { out[..] == "!" }); n += 1;
    } } } } }
    let no_labels: observe_prometheus::Label[>..] = []; let bounds = [1000, 2000];
    for left in 4 { for right in 4 { for total in 4 {
        let counts = [left, right]; var out = str("");
        let rc = observe_prometheus::histogram("t", no_labels, bounds, counts, total, 0, -1, 1024, out);
        let ok = left <= right && right <= total;
        let gold = str("# TYPE t histogram\nt_bucket{le=\"0.001\"} ", left, "\nt_bucket{le=\"0.002\"} ", right, "\nt_bucket{le=\"+Inf\"} ", total, "\nt_sum 0\nt_count ", total, "\n");
        law(n, ok, rc == 0, if ok { out[..] == gold[..] } else { out.len == 0 }); n += 1;
    } } }
    let limits = [1000000, 2000000, 4000000, 8000000, 16000000, 32000000, 64000000, 128000000, 256000000, 512000000, 1024000000, 2048000000, 4096000000, 8192000000, 16384000000];
    for family in 7 { for index in 15 { for offset in 3 {
        let scale = if family == 0 { 1 } else { 8 };
        let elapsed = scale * limits[index] + offset - 1;
        var d = observe_prometheus::Duration { family: family, name: "", failed: false, .. };
        let ok = observe_prometheus::record(d, elapsed);
        var post = d.total == 1 && d.nanos == elapsed;
        for i in 15 { post = post && d.counts[i] == (if i > index || (i == index && offset <= 1) { 1 } else { 0 }); }
        law(n, true, ok, post); n += 1;
    } } }
    for state in 10 { for count in 3 { for same in 2 {
        var registry = observe_prometheus::Registry { .. };
        assert(observe_prometheus::backend(registry, "a", "s", 6, 4));
        let key = if same == 1 { "a" } else { "b" };
        let want = state > 0 && state < 9 && count > 0;
        let ok = observe_prometheus::backend(registry, key, "s", state - 1, count - 1);
        let added = same == 0 && want;
        var post = registry.servers.len == (if added { 2 } else { 1 });
        if !want || added { post = post && registry.servers[0].state == 6 && registry.servers[0].connections == 4; }
        if want {
            let item = registry.servers[registry.servers.len - 1];
            post = post && item.state == state - 1 && item.connections == count - 1;
        }
        let deleted = observe_prometheus::remove_backend(registry, key, "s");
        post = post && deleted == (same == 1 || want) && registry.servers.len == 1 - same;
        law(n, want, ok, post); n += 1;
    } } }
    let maximum = 9223372036854775807;
    for time in [0, 1, maximum - 1, maximum] { for extra in [-1, 0, 1, 2] { for full in 2 {
        let total = if full == 1 { maximum } else { 1 };
        var d = observe_prometheus::Duration { family: 1, name: "", failed: true, nanos: time, total: total, .. };
        let expected = full == 0 && extra >= 0 && extra <= maximum - time;
        let ok = observe_prometheus::record(d, extra);
        let post = if expected { d.total == 2 && d.nanos == time + extra && d.counts[0] == 1 } else { d.total == total && d.nanos == time && d.counts[0] == 0 };
        law(n, expected, ok, post); n += 1;
    } } }
    let inputs = [-maximum - 1, -1250000000, -1000000000, -999999999, -1, 0, 1, 999999999, 1000000000, 1250000000, maximum];
    let expected_ns = ["-9223372036.854775808", "-1.25", "-1", "-0.999999999", "-0.000000001", "0", "0.000000001", "0.999999999", "1", "1.25", "9223372036.854775807"];
    for i in inputs.len {
        var registry = observe_prometheus::Registry { .. };
        let ok = observe_prometheus::certificate(registry, "CN=agent", "", inputs[i]);
        var data = str(""); let rc = observe_prometheus::gather(registry, 1024, data);
        law(n, true, ok && rc == 0, ends_with(data, str("} ", expected_ns[i], "\n"))); n += 1;
    }
    let gauge = "apiserver_encryption_config_controller_automatic_reload_last_timestamp_seconds";
    let total = "apiserver_encryption_config_controller_automatic_reloads_total";
    let times = ["", "9.75", "1.01e+01", "11", "NaN"];
    let counters = ["", "{status=\"failure\"} 9", "{status=\"success\"} 2", "{status=\"success\",status=\"failure\"} 5", "{status=\"success\"} +Inf"];
    let seconds = [0, 9, 10, 11, 0];
    for a in times.len { for b in counters.len { for initial in 2 { for order in 2 {
        var t = str(""); var c = str("");
        if a > 0 { t.append(str("# TYPE ", gauge, " gauge\n", gauge, " ", times[a], "\n")); }
        if b > 0 { c.append(str("# TYPE ", total, " counter\n", total, counters[b], "\n")); }
        let text = if order == 0 { str(t, c) } else { str(c, t) };
        var result = observe_prometheus::Reload { 42, 43 };
        let rc = observe_prometheus::reload_metrics(text, initial == 1, 10, result);
        let expected = if a == 4 || b >= 3 { 4 } else if initial == 1 && a == 0 && b == 0 { 0 } else if a == 0 { 6 } else if b == 0 { 7 } else if a == 3 { 8 } else { 0 };
        let count = if b == 2 { 2 } else { 0 };
        let post = if expected == 0 { result.updated == seconds[a] && result.successes == count } else { result.updated == 42 && result.successes == 43 };
        law(n, expected == 0, rc == 0, rc == expected && post); n += 1;
    } } } }
    let baseline = observe_prometheus::Reload { 10, 2 };
    for delta in [-1, 0, 1] { for count in [1, 2, 3] { for ms in [-1, 0, 5000, 119999, 120000, 120001] {
        let doc = str("# TYPE ", gauge, " gauge\n", gauge, " ", 10 + delta, "\n# TYPE ", total, " counter\n", total, "{status=\"success\"} ", count, "\n");
        var output = observe_prometheus::Reload { 42, 43 };
        let code = observe_prometheus::poll_reload(doc, 11, ms, baseline, output);
        let want = if ms < 0 { 4 } else if ms >= 120000 { 10 } else if delta == 1 && count == 3 { 0 } else { 9 };
        let keep = if want == 0 { output.updated == 11 && output.successes == 3 } else { output.updated == 42 && output.successes == 43 };
        law(n, want == 0, code == 0, code == want && keep); n += 1;
    } } }
}
