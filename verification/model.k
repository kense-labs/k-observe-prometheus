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
}
