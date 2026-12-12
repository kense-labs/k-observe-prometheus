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

// Single-owner K3s metric registry. All durations are integer nanoseconds.
struct Backend { name: u8[..512], server: u8[..512], state: i64, connections: i64 }
struct Expiry { subject: u8[..512], usages: u8[..512], remaining: i64 }
struct Duration {
    family: i64, name: u8[..512], failed: bool,
    counts: i64[15] = [0; 15], total: i64 = 0, nanos: i64 = 0,
}
root struct Registry {
    servers: Backend[>..] = [], certificates: Expiry[>..] = [], durations: Duration[>..] = [],
}
fn label_value(s: const u8[:]) -> bool {
    return s.len <= 512 && !contains(s, 0) && !contains(s, 13) && metric_utf8::valid(s);
}
fn backend(r: Registry&, name: const u8[:], server: const u8[:], state: i64, connections: i64) -> bool {
    if state < 0 || state > 7 || connections < 0 || name.len == 0 || server.len == 0 || !label_value(name) || !label_value(server) { return false; }
    for i in r.servers.len {
        if r.servers[i].name[..] == name && r.servers[i].server[..] == server {
            r.servers[i].state = state; r.servers[i].connections = connections; return true;
        }
    }
    if r.servers.len >= 1024 { return false; }
    r.servers.push(Backend { name, server, state, connections }); return true;
}
fn remove_backend(r: Registry&, name: const u8[:], server: const u8[:]) -> bool {
    for i in r.servers.len {
        if r.servers[i].name[..] == name && r.servers[i].server[..] == server {
            for j in i + 1..r.servers.len { r.servers[j - 1] = r.servers[j]; }
            r.servers.pop(); return true;
        }
    }
    return false;
}
fn certificate(r: Registry&, subject: const u8[:], usages: const u8[:], remaining_ns: i64) -> bool {
    if !label_value(subject) || !label_value(usages) { return false; }
    for i in r.certificates.len {
        if r.certificates[i].subject[..] == subject && r.certificates[i].usages[..] == usages {
            r.certificates[i].remaining = remaining_ns; return true;
        }
    }
    if r.certificates.len >= 1024 { return false; }
    r.certificates.push(Expiry { subject, usages, remaining_ns }); return true;
}
fn metric_name(id: i64) -> const u8[:] {
    let names = ["k3s_loadbalancer_dial_duration_seconds", "k3s_etcd_snapshot_save_duration_seconds", "k3s_etcd_snapshot_save_local_duration_seconds", "k3s_etcd_snapshot_save_s3_duration_seconds", "k3s_etcd_snapshot_reconcile_duration_seconds", "k3s_etcd_snapshot_reconcile_local_duration_seconds", "k3s_etcd_snapshot_reconcile_s3_duration_seconds", "k3s_loadbalancer_server_connections", "k3s_loadbalancer_server_health", "k3s_certificate_expiration_seconds"];
    return if id >= 0 && id < names.len { names[id] } else { "" };
}
fn metric_help(id: i64) -> const u8[:] {
    let help = ["Time to dial a load balancer backend in seconds.", "Time to complete an etcd snapshot in seconds.", "Time to save an etcd snapshot locally in seconds.", "Time to upload an etcd snapshot to S3 in seconds.", "Time to reconcile the etcd snapshot list in seconds.", "Time to list local snapshots in seconds.", "Time to list S3 snapshots in seconds.", "Open connections to a load balancer backend.", "Backend state from 0 (invalid) through 7 (active).", "Seconds remaining before certificate expiry."];
    return if id >= 0 && id < help.len { help[id] } else { "" };
}
fn boundary(family: i64, index: i64) -> i64 {
    if family < 0 || family > 6 || index < 0 || index >= 15 { return -1; }
    return (if family == 0 { 1000000 } else { 8000000 }) << index;
}
fn record(d: Duration&, elapsed: i64) -> bool {
    if elapsed < 0 || d.family < 0 || d.family > 6 || d.total < 0 || d.total == 9223372036854775807 || d.nanos < 0 || elapsed > 9223372036854775807 - d.nanos { return false; }
    var last = 0;
    for count in d.counts { if count < last || count > d.total { return false; } last = count; }
    for i in 15 { if elapsed <= boundary(d.family, i) { d.counts[i] += 1; } }
    d.total += 1; d.nanos += elapsed; return true;
}
fn observe(r: Registry&, family: i64, name: const u8[:], failed: bool, elapsed: i64) -> bool {
    if family < 0 || family > 6 || (family == 0) != (name.len > 0) || !label_value(name) { return false; }
    for i in r.durations.len {
        if r.durations[i].family == family && r.durations[i].failed == failed && r.durations[i].name[..] == name {
            return record(r.durations[i], elapsed);
        }
    }
    var next = Duration { family: family, name: name, failed: failed, .. };
    if r.durations.len >= 128 || !record(next, elapsed) { return false; }
    r.durations.push(next); return true;
}
fn decimal_ns(ns: i64) -> u8[>..] {
    var data = str("");
    if ns < 0 { data.push('-'); }
    let whole = ns / 1000000000; var part = ns - whole * 1000000000;
    if part < 0 { part = -part; }
    data.append(str(if whole < 0 { -whole } else { whole }));
    if part > 0 { data.push('.'); }
    var scale = 100000000;
    while part > 0 { data.push((48 + part / scale) as u8); part %= scale; scale /= 10; }
    return data;
}
fn heading(id: i64, data: u8[>..]&) {
    let name = metric_name(id);
    data.append(str("# HELP ", name, " ", metric_help(id), "\n# TYPE ", name, if id < 7 { " histogram\n" } else { " gauge\n" }));
}
fn emit_duration(d: const Duration&, data: u8[>..]&) -> bool {
    let name = metric_name(d.family); var attrs = str("");
    let status = Label { "status", if d.failed { "error" } else { "success" } };
    if d.family == 0 {
        if !attributes([Label { "name", d.name[..] }, status], true, attrs) { return false; }
    } else if !attributes([status], true, attrs) { return false; }
    var last = 0;
    if d.total < 1 || d.nanos < 0 { return false; }
    for i in 15 {
        if d.counts[i] < last || d.counts[i] > d.total { return false; }
        last = d.counts[i];
        sample(name, "_bucket", attrs, decimal_ns(boundary(d.family, i)), str(last), -1, data);
    }
    sample(name, "_bucket", attrs, "+Inf", str(d.total), -1, data);
    sample(name, "_sum", attrs, "", decimal_ns(d.nanos), -1, data);
    sample(name, "_count", attrs, "", str(d.total), -1, data);
    return true;
}
fn gather(r: const Registry&, limit: i64, out: u8[>..]&) -> i64 {
    var data = str("");
    if limit < 0 { return 3; }
    let bound = min(limit, 4194304);
    for family in 7 {
        var started = false;
        for d in r.durations {
            if d.family != family { continue; }
            if !started { heading(family, data); started = true; }
            if !emit_duration(d, data) { return 2; }
            if data.len > bound { return 3; }
        }
    }
    for id in [7, 8] {
        if r.servers.len > 0 { heading(id, data); }
        for peer in r.servers {
            var attrs = str("");
            if !attributes([Label { "name", peer.name[..] }, Label { "server", peer.server[..] }], false, attrs) { return 1; }
            sample(metric_name(id), "", attrs, "", str(if id == 7 { peer.connections } else { peer.state }), -1, data);
            if data.len > bound { return 3; }
        }
    }
    if r.certificates.len > 0 { heading(9, data); }
    for cert in r.certificates {
        var attrs = str("");
        if !attributes([Label { "subject", cert.subject[..] }, Label { "usages", cert.usages[..] }], false, attrs) { return 1; }
        sample(metric_name(9), "", attrs, "", decimal_ns(cert.remaining), -1, data);
        if data.len > bound { return 3; }
    }
    out.clear(); out.append(data); return 0;
}
