namespace observe_prometheus;
import std;
import .internal.metric_utf8;
import net;
import os;
struct Label { key: u8[..128], value: u8[..512] }
fn prometheus_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid metric or label"; } if rc == 2 { return "inconsistent histogram"; } if rc == 3 { return "output budget exceeded"; } if rc == 4 { return "invalid scrape"; } return "transport failed";
}
fn identifier(s: const u8[:], metric: bool) -> bool {
    if s.len == 0 || s.len > 255 || (!metric && starts_with(s, "__")) { return false; }
    for i in s.len { let c = s[i]; if !(c == 95 || (metric && c == 58) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (i > 0 && c >= 48 && c <= 57)) { return false; } } return true;
}
fn attributes(labels: const Label[:], hist: bool, buf: u8[>..]&) -> bool {
    if labels.len > 16 { return false; }
    for j in labels.len {
        let k = labels[j].key[..]; let v = labels[j].value[..];
        if !identifier(k, false) || (hist && k == "le") || !metric_utf8::valid(v) || contains(v, 0) || contains(v, 13) { return false; }
        for i in j { if labels[i].key[..] == k { return false; } }
        if j > 0 { buf.push(44); } buf.append(k); buf.append("=\"");
        for c in v { if c == 10 { buf.append("\\n"); } else { if c == 34 || c == 92 { buf.push(92); } buf.push(c); } }
        buf.push(34);
    }
    return true;
}
fn seconds(us: i64, buf: u8[>..]&) {
    buf.append(str(us / 1000000)); var remainder = us % 1000000;
    if remainder == 0 { return; } buf.push(46);
    var scale = 100000; while remainder > 0 { buf.push((48 + remainder / scale) as u8); remainder %= scale; scale /= 10; }
}
fn sample(name: const u8[:], suffix: const u8[:], attrs: const u8[:], bound: const u8[:], value: const u8[:], stamp: i64, buf: u8[>..]&) {
    buf.append(name); buf.append(suffix);
    if attrs.len > 0 || bound.len > 0 {
        buf.push(123); buf.append(attrs);
        if bound.len > 0 { if attrs.len > 0 { buf.push(44); } buf.append("le=\""); buf.append(bound); buf.push(34); }
        buf.push(125);
    }
    buf.push(32); buf.append(value); if stamp >= 0 { buf.append(str(" ", stamp)); } buf.push(10);
}
fn publish(buf: const u8[:], limit: i64, out: u8[>..]&) -> i64 {
    if limit < out.len || buf.len > limit - out.len { return 3; }
    out.append(buf); return 0;
}
// Emit one complete metric family. The caller owns the scrape buffer.
fn expose_metrics(name: const u8[:], labels: const Label[:], value: i64, counter: bool, stamp: i64, limit: i64, out: u8[>..]&) -> i64 {
    var attrs = str("");
    if !identifier(name, true) || !attributes(labels, false, attrs) || stamp < -1 || (counter && value < 0) { return 1; }
    var buf = str("# TYPE ", name, if counter { " counter\n" } else { " gauge\n" });
    sample(name, "", attrs, "", str(value), stamp, buf); return publish(buf, limit, out);
}
fn histogram(name: const u8[:], labels: const Label[:], bounds: const i64[:], counts: const i64[:], total: i64, sum_us: i64, stamp: i64, limit: i64, out: u8[>..]&) -> i64 {
    var attrs = str(""); if !identifier(name, true) || !attributes(labels, true, attrs) || stamp < -1 { return 1; }
    if bounds.len == 0 || bounds.len != counts.len || counts.len > 32 || sum_us < 0 || total < 0 || (total == 0 && sum_us != 0) { return 2; }
    var buf = str("# TYPE ", name, " histogram\n");
    for i in bounds.len {
        if bounds[i] < 0 || counts[i] < 0 || counts[i] > total || (i > 0 && (bounds[i] <= bounds[i - 1] || counts[i] < counts[i - 1])) { return 2; }
        var upper = str(""); seconds(bounds[i], upper); sample(name, "_bucket", attrs, upper, str(counts[i]), stamp, buf);
    }
    sample(name, "_bucket", attrs, "+Inf", str(total), stamp, buf);
    var sum = str(""); seconds(sum_us, sum); sample(name, "_sum", attrs, "", sum, stamp, buf);
    sample(name, "_count", attrs, "", str(total), stamp, buf);
    return publish(buf, limit, out);
}
fn serve_metrics(fd: i64, ms: i32, body: const u8[:]) -> i64 {
    if fd <= 0 { return 5; } defer net::close(fd);
    if ms <= 0 || ms > 60000 || body.len > 4194304 { return 4; }
    let end = clock_ns() + (ms as i64) * 1000000; var header = str("");
    while find(header, "\r\n\r\n") < 0 {
        let left = (end - clock_ns()) / 1000000; if left <= 0 || !net::set_timeout(fd, left as i32, ms) { return 5; }
        if net::read(fd, header, 1024) <= 0 { return 5; } if header.len > 8192 { return 4; }
    }
    if !starts_with(header, "GET /metrics HTTP/1.1\r\n") { return 4; }
    let reply = str("HTTP/1.1 200 OK\r\nContent-Type: text/plain; version=0.0.4; charset=utf-8\r\nConnection: close\r\nContent-Length: ", body.len, "\r\n\r\n", body);
    if !net::write_all(fd, reply) { return 5; } return 0;
}
