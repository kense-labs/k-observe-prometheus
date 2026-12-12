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
    print("E2E OK");
}
