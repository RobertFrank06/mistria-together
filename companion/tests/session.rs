//! End-to-end tests of the companion: real hub, real sockets, real files.
//! `FakeGame` plays the part of the mod, speaking the same file protocol as
//! `MtIpc.gml`.

mod common;

use mistria_together::proto::{
    read_frame, write_frame, Frame, Hello, Role, MAX_PEERS, WIRE_VERSION,
};
use mistria_together::{Companion, Mode, Options};
use serde_json::{json, Value};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::io::{AsyncReadExt, AsyncWriteExt};

struct FakeGame {
    dir: PathBuf,
    sid: String,
    name: String,
    hb: u64,
    epoch: String,
    in_seq: u64,
    out_seq: u64,
    ready: bool,
    inbox: Vec<(i64, Value)>,
}

impl FakeGame {
    fn new(dir: PathBuf, name: &str) -> FakeGame {
        std::fs::create_dir_all(&dir).unwrap();
        let sid = format!("{}{}", name.to_lowercase(), std::process::id());
        FakeGame {
            dir,
            sid,
            name: name.into(),
            hb: 0,
            epoch: String::new(),
            in_seq: 0,
            out_seq: 0,
            ready: true,
            inbox: vec![],
        }
    }

    fn write(&self, name: &str, text: &str) {
        let tmp = self.dir.join("game.tmp");
        std::fs::write(&tmp, text).unwrap();
        std::fs::rename(tmp, self.dir.join(name)).unwrap();
    }

    /// One "frame": heartbeat, pairing, read inbound batches.
    fn pump(&mut self) {
        self.hb += 1;
        let game = json!({ "proto": 1, "ver": "test", "sid": self.sid, "hb": self.hb, "ready": self.ready, "name": self.name, "farm": "F", "farm_id": "4242" });
        self.write("game.json", &game.to_string());
        if let Ok(bytes) = std::fs::read(self.dir.join("link.json")) {
            if let Ok(link) = serde_json::from_slice::<Value>(&bytes) {
                let epoch = link["epoch"].as_str().unwrap_or("").to_string();
                if epoch != self.epoch {
                    self.epoch = epoch;
                    self.in_seq = 0;
                    self.out_seq = 0;
                }
            }
        }
        loop {
            let path = self.dir.join(format!(
                "l_{}_{}_{}.json",
                self.epoch, self.sid, self.in_seq
            ));
            let Ok(bytes) = std::fs::read(&path) else {
                break;
            };
            let _ = std::fs::remove_file(&path);
            self.in_seq += 1;
            let batch: Value = serde_json::from_slice(&bytes).expect("batch is valid json");
            for m in batch["m"].as_array().unwrap() {
                self.inbox.push((m["f"].as_i64().unwrap(), m["d"].clone()));
            }
        }
    }

    fn send(&mut self, to: i64, unreliable: bool, data: Value) {
        assert!(!self.epoch.is_empty(), "not paired yet");
        let batch = json!({ "m": [{ "to": to, "u": if unreliable { 1 } else { 0 }, "d": data }] });
        self.write(
            &format!("g_{}_{}_{}.json", self.sid, self.epoch, self.out_seq),
            &batch.to_string(),
        );
        self.out_seq += 1;
    }

    fn take(&mut self, t: &str) -> Option<(i64, Value)> {
        let pos = self.inbox.iter().position(|(_, d)| d["t"] == t)?;
        Some(self.inbox.remove(pos))
    }
}

/// Pump all games until `cond` holds.
async fn until(
    games: &mut [&mut FakeGame],
    what: &str,
    mut cond: impl FnMut(&mut [&mut FakeGame]) -> bool,
) {
    let deadline = Instant::now() + Duration::from_secs(20);
    loop {
        for g in games.iter_mut() {
            g.pump();
        }
        if cond(games) {
            return;
        }
        assert!(Instant::now() < deadline, "timed out waiting for: {what}");
        tokio::time::sleep(Duration::from_millis(16)).await;
    }
}

async fn host(dir: &Path, password: Option<&str>) -> (Companion, String) {
    let c = Companion::start(Options {
        mode: Mode::Host {
            port: 0,
            relay: None,
        },
        password: password.map(String::from),
        ipc_dirs: vec![dir.to_path_buf()],
        rescan: None,
    })
    .await
    .unwrap();
    let addr = format!("127.0.0.1:{}", c.hub_addr.unwrap().port());
    (c, addr)
}

async fn join(dir: &Path, addr: &str, password: Option<&str>) -> Companion {
    Companion::start(Options {
        mode: Mode::Join { addr: addr.into() },
        password: password.map(String::from),
        ipc_dirs: vec![dir.to_path_buf()],
        rescan: None,
    })
    .await
    .unwrap()
}

#[tokio::test(flavor = "multi_thread")]
async fn two_players_exchange_messages() {
    let tmp = tempfile::tempdir().unwrap();
    let (hd, gd) = (tmp.path().join("h"), tmp.path().join("g"));
    let mut h = FakeGame::new(hd.clone(), "Host");
    let mut g = FakeGame::new(gd.clone(), "Guest");

    let (_hc, addr) = host(&hd, None).await;
    until(&mut [&mut h], "host welcome", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    let (from, w) = h.take("welcome").unwrap();
    assert_eq!(from, -1);
    assert_eq!(w["id"], w["host"]);
    let host_id = w["id"].as_i64().unwrap();

    let _gc = join(&gd, &addr, None).await;
    until(
        &mut [&mut h, &mut g],
        "guest welcome + host sees join",
        |gs| {
            gs[1].inbox.iter().any(|(_, d)| d["t"] == "welcome")
                && gs[0].inbox.iter().any(|(_, d)| d["t"] == "join")
        },
    )
    .await;
    let (_, gw) = g.take("welcome").unwrap();
    let guest_id = gw["id"].as_i64().unwrap();
    assert_ne!(guest_id, host_id);
    assert_eq!(gw["host"].as_i64().unwrap(), host_id);
    assert_eq!(gw["peers"][0]["name"], "Host");
    let (_, j) = h.take("join").unwrap();
    assert_eq!(j["name"], "Guest");
    assert_eq!(j["id"].as_i64().unwrap(), guest_id);

    // Reliable, in order, both directions, with awkward content.
    for i in 0..50 {
        h.send(
            -1,
            false,
            json!({ "t": "r", "i": i, "text": "quote \" backslash \\ unicode \u{00e9}\u{1F33E}" }),
        );
        g.send(-2, false, json!({ "t": "q", "i": i }));
    }
    until(&mut [&mut h, &mut g], "100 reliable messages", |gs| {
        gs[0].inbox.iter().filter(|(_, d)| d["t"] == "q").count() == 50
            && gs[1].inbox.iter().filter(|(_, d)| d["t"] == "r").count() == 50
    })
    .await;
    for i in 0..50 {
        let (from, d) = g.take("r").unwrap();
        assert_eq!((from, d["i"].as_i64().unwrap()), (host_id, i));
        assert_eq!(d["text"], "quote \" backslash \\ unicode \u{00e9}\u{1F33E}");
        let (from, d) = h.take("q").unwrap();
        assert_eq!((from, d["i"].as_i64().unwrap()), (guest_id, i));
    }

    // Unreliable traffic arrives too on a healthy link (UDP on loopback, or
    // the TCP fallback before the UDP path is confirmed).
    for i in 0..30 {
        g.send(-1, true, json!({ "t": "p", "s": i }));
        h.pump();
        g.pump();
        tokio::time::sleep(Duration::from_millis(10)).await;
    }
    until(&mut [&mut h, &mut g], "poses", |gs| {
        gs[0].inbox.iter().filter(|(_, d)| d["t"] == "p").count() >= 25
    })
    .await;

    // Addressed to one peer.
    h.send(guest_id, false, json!({ "t": "direct" }));
    until(&mut [&mut h, &mut g], "direct message", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "direct")
    })
    .await;

    // Ping statistics show up.
    until(&mut [&mut h, &mut g], "stats", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "stat")
    })
    .await;
}

#[tokio::test(flavor = "multi_thread")]
async fn blob_transfer_and_three_players() {
    let tmp = tempfile::tempdir().unwrap();
    let dirs: Vec<PathBuf> = ["h", "a", "b"].iter().map(|n| tmp.path().join(n)).collect();
    let mut h = FakeGame::new(dirs[0].clone(), "Host");
    let mut a = FakeGame::new(dirs[1].clone(), "A");
    let mut b = FakeGame::new(dirs[2].clone(), "B");
    let (_hc, addr) = host(&dirs[0], Some("pw")).await;
    until(&mut [&mut h], "host online", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    let _ac = join(&dirs[1], &addr, Some("pw")).await;
    let _bc = join(&dirs[2], &addr, Some("pw")).await;
    until(&mut [&mut h, &mut a, &mut b], "everyone online", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "welcome")
            && gs[2].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    let a_id = a.take("welcome").unwrap().1["id"].as_i64().unwrap();

    // 3 MB of compressible-but-not-trivial data to one guest only.
    let mut data = Vec::new();
    let mut x: u32 = 12345;
    while data.len() < 3_000_000 {
        x = x.wrapping_mul(1664525).wrapping_add(1013904223);
        data.extend_from_slice(format!("{{\"node\":{},\"v\":{}}},", x % 977, x >> 20).as_bytes());
    }
    std::fs::write(dirs[0].join("blob_out_1_world.json"), &data).unwrap();
    h.send(-3, false, json!({ "t": "blob", "to": a_id, "kind": "world", "file": "blob_out_1_world.json", "meta": { "day": 4 } }));
    // Ordinary traffic keeps flowing while the transfer runs.
    h.send(-1, false, json!({ "t": "during" }));
    until(&mut [&mut h, &mut a, &mut b], "blob arrives", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "blob")
    })
    .await;
    let (from, blob) = a.take("blob").unwrap();
    assert_eq!(from, -1);
    assert_eq!(blob["kind"], "world");
    assert_eq!(blob["meta"]["day"], 4);
    let got = std::fs::read(dirs[1].join(blob["file"].as_str().unwrap())).unwrap();
    assert!(got == data, "blob content differs");
    assert!(
        !dirs[0].join("blob_out_1_world.json").exists(),
        "sent file is consumed"
    );
    assert!(b.take("blob").is_none(), "blob was addressed to A only");
    until(
        &mut [&mut h, &mut a, &mut b],
        "broadcast reaches both",
        |gs| {
            gs[1].inbox.iter().any(|(_, d)| d["t"] == "during")
                && gs[2].inbox.iter().any(|(_, d)| d["t"] == "during")
        },
    )
    .await;
}

#[tokio::test(flavor = "multi_thread")]
async fn guest_survives_host_leaving_and_wrong_password() {
    let tmp = tempfile::tempdir().unwrap();
    let (hd, gd) = (tmp.path().join("h"), tmp.path().join("g"));
    let mut h = FakeGame::new(hd.clone(), "Host");
    let mut g = FakeGame::new(gd.clone(), "Guest");
    let (_hc, addr) = host(&hd, Some("secret")).await;
    until(&mut [&mut h], "host online", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;

    // Wrong password: refused with a reason the player can read.
    let bad = join(&gd, &addr, Some("nope")).await;
    until(&mut [&mut h, &mut g], "refusal reaches the game", |gs| {
        std::fs::read_to_string(gs[1].dir.join("link.json"))
            .map(|s| s.contains("wrong password"))
            .unwrap_or(false)
    })
    .await;
    assert!(g.take("welcome").is_none());
    bad.stop();

    let _gc = join(&gd, &addr, Some("secret")).await;
    until(&mut [&mut h, &mut g], "guest online", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    g.inbox.clear();

    // The host goes back to the title screen: the guest is told, then
    // reconnects by itself once the host is back in a save.
    h.ready = false;
    until(&mut [&mut h, &mut g], "guest told the host left", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "bye")
    })
    .await;
    g.inbox.clear();
    h.inbox.clear();
    h.ready = true;
    until(&mut [&mut h, &mut g], "both back online", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "welcome")
            && gs[1].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    g.send(-2, false, json!({ "t": "again" }));
    until(&mut [&mut h, &mut g], "traffic after reconnect", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "again")
    })
    .await;
}

async fn menu(dir: &Path) -> Companion {
    Companion::start(Options {
        mode: Mode::Menu,
        password: None,
        ipc_dirs: vec![dir.to_path_buf()],
        rescan: None,
    })
    .await
    .unwrap()
}

fn link(dir: &Path) -> Value {
    std::fs::read(dir.join("link.json"))
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or(Value::Null)
}

/// The background companion does nothing until the game's menu asks, finds
/// hosts on the local network, and can be switched off again.
#[tokio::test(flavor = "multi_thread")]
async fn driven_from_the_game_menu() {
    let tmp = tempfile::tempdir().unwrap();
    let (hd, gd) = (tmp.path().join("h"), tmp.path().join("g"));
    let mut h = FakeGame::new(hd.clone(), "MenuHost");
    let mut g = FakeGame::new(gd.clone(), "Guest");
    let _hc = menu(&hd).await;
    let _gc = menu(&gd).await;

    until(&mut [&mut h, &mut g], "companions idle", |gs| {
        link(&gs[0].dir)["mode"] == "off" && link(&gs[1].dir)["mode"] == "off"
    })
    .await;
    assert!(h.take("welcome").is_none());

    let port = common::free_port();
    h.write(
        "control.json",
        &json!({ "seq": 1, "mode": "host", "port": port }).to_string(),
    );
    until(&mut [&mut h, &mut g], "host online", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;

    // The guest's companion hears the host's beacon.
    let mut addr = format!("127.0.0.1:{port}");
    let deadline = Instant::now() + Duration::from_secs(6);
    let mut found = false;
    while Instant::now() < deadline && !found {
        h.pump();
        g.pump();
        if let Some(game) = link(&gd)["lan"]
            .as_array()
            .and_then(|l| l.iter().find(|e| e["name"] == "MenuHost"))
        {
            assert_eq!(game["players"], 1);
            addr = game["addr"].as_str().unwrap().to_string();
            found = true;
        }
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
    if cfg!(target_os = "linux") {
        assert!(found, "host was not discovered on the local network");
    }

    g.write(
        "control.json",
        &json!({ "seq": 1, "mode": "join", "addr": addr }).to_string(),
    );
    until(&mut [&mut h, &mut g], "guest online", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "welcome") && link(&gs[1].dir)["mode"] == "join"
    })
    .await;
    g.send(-2, false, json!({ "t": "hello-host" }));
    until(&mut [&mut h, &mut g], "message reaches host", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "hello-host")
    })
    .await;

    // Disconnect from the menu.
    g.inbox.clear();
    g.write(
        "control.json",
        &json!({ "seq": 2, "mode": "off" }).to_string(),
    );
    until(&mut [&mut h, &mut g], "guest disconnected", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "bye")
            && gs[0].inbox.iter().any(|(_, d)| d["t"] == "leave")
            && link(&gs[1].dir)["mode"] == "off"
    })
    .await;
}

/// A game at the title screen (no save loaded, so not ready) can ask a host
/// about its farm without joining, and a running session is not disturbed.
#[tokio::test(flavor = "multi_thread")]
async fn session_info_before_ready() {
    let tmp = tempfile::tempdir().unwrap();
    let (hd, gd) = (tmp.path().join("h"), tmp.path().join("g"));
    let mut h = FakeGame::new(hd.clone(), "InfoHost");
    let mut g = FakeGame::new(gd.clone(), "Title");
    g.ready = false;
    let _hc = menu(&hd).await;
    let _gc = menu(&gd).await;
    let port = common::free_port();

    // Nobody hosts yet: the answer is an error, not a hang.
    g.write(
        "control.json",
        &json!({ "seq": 1, "mode": "query", "addr": format!("127.0.0.1:{port}") }).to_string(),
    );
    until(&mut [&mut h, &mut g], "query error", |gs| {
        !link(&gs[1].dir)["info_error"]
            .as_str()
            .unwrap_or("")
            .is_empty()
    })
    .await;

    h.write(
        "control.json",
        &json!({ "seq": 1, "mode": "host", "port": port }).to_string(),
    );
    until(&mut [&mut h, &mut g], "host online", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    g.write(
        "control.json",
        &json!({ "seq": 2, "mode": "query", "addr": format!("127.0.0.1:{port}") }).to_string(),
    );
    until(&mut [&mut h, &mut g], "query answer", |gs| {
        link(&gs[1].dir)["info"]["farm_id"] == "4242"
    })
    .await;
    let info = link(&gd)["info"].clone();
    assert_eq!(info["farm_name"], "F");
    assert_eq!(info["host_name"], "InfoHost");
    assert_eq!(info["players"], 1);
    // The asker never joined the roster.
    assert!(g.take("welcome").is_none());
}

/// W6: hosting through a relay needs only the game's control.json (no
/// terminal `host --relay` command).
#[tokio::test(flavor = "multi_thread")]
async fn host_through_a_relay_from_control_json() {
    let relay = mistria_together::hub::Hub::start(
        "127.0.0.1:0".parse().unwrap(),
        mistria_together::hub::HubConfig {
            password: None,
            host_key: None,
        },
    )
    .await
    .unwrap();
    let relay_addr = format!("127.0.0.1:{}", relay.tcp_addr.port());
    let tmp = tempfile::tempdir().unwrap();
    let (hd, gd) = (tmp.path().join("h"), tmp.path().join("g"));
    let mut h = FakeGame::new(hd.clone(), "RelayHost");
    let mut g = FakeGame::new(gd.clone(), "Guest");
    let _hc = menu(&hd).await;
    let _gc = menu(&gd).await;
    until(&mut [&mut h, &mut g], "companions idle", |gs| {
        link(&gs[0].dir)["mode"] == "off" && link(&gs[1].dir)["mode"] == "off"
    })
    .await;
    h.write(
        "control.json",
        &json!({ "seq": 1, "mode": "host", "relay": relay_addr }).to_string(),
    );
    until(&mut [&mut h, &mut g], "host online at the relay", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    let want = relay_addr.clone();
    until(&mut [&mut h, &mut g], "link.json names the relay", |gs| {
        link(&gs[0].dir)["addr"] == want.as_str()
    })
    .await;
    g.write(
        "control.json",
        &json!({ "seq": 1, "mode": "join", "addr": relay_addr }).to_string(),
    );
    until(&mut [&mut h, &mut g], "guest online", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    g.send(-2, false, json!({ "t": "via-relay" }));
    until(
        &mut [&mut h, &mut g],
        "message reaches the host through the relay",
        |gs| gs[0].inbox.iter().any(|(_, d)| d["t"] == "via-relay"),
    )
    .await;
    // Re-sending the same choice must not restart the session.
    h.inbox.clear();
    h.write(
        "control.json",
        &json!({ "seq": 2, "mode": "host", "relay": relay_addr }).to_string(),
    );
    for _ in 0..30 {
        h.pump();
        tokio::time::sleep(Duration::from_millis(30)).await;
    }
    assert!(
        h.take("bye").is_none(),
        "the same relay choice kept the session"
    );
}

/// A refusal that retrying cannot fix stops the retries, but the player asking
/// again (here: with the right password this time) must be tried at once.
#[tokio::test(flavor = "multi_thread")]
async fn asking_again_after_a_refusal_is_tried_again() {
    let relay = mistria_together::hub::Hub::start(
        "127.0.0.1:0".parse().unwrap(),
        mistria_together::hub::HubConfig {
            password: Some("relaypw".into()),
            host_key: None,
        },
    )
    .await
    .unwrap();
    let relay_addr = format!("127.0.0.1:{}", relay.tcp_addr.port());
    let tmp = tempfile::tempdir().unwrap();
    let hd = tmp.path().join("h");
    let mut h = FakeGame::new(hd.clone(), "RelayHost");
    let _hc = menu(&hd).await;
    until(&mut [&mut h], "companion idle", |gs| {
        link(&gs[0].dir)["mode"] == "off"
    })
    .await;
    let host = |seq: u32, password: &str| {
        json!({ "seq": seq, "mode": "host", "relay": relay_addr, "password": password }).to_string()
    };
    h.write("control.json", &host(1, "wrong"));
    until(&mut [&mut h], "refusal reaches the game", |gs| {
        link(&gs[0].dir)["detail"]
            .as_str()
            .is_some_and(|d| d.contains("wrong password"))
    })
    .await;
    h.write("control.json", &host(2, "relaypw"));
    until(&mut [&mut h], "host online at the relay", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
}

/// Over a real connection a frame arrives in pieces, while the companion's
/// timer and the game's own messages keep waking it. None of that may lose the
/// part already read (S7).
#[tokio::test(flavor = "multi_thread")]
async fn a_frame_arriving_in_pieces_is_not_lost() {
    use mistria_together::proto::{RelayKind, Welcome};

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap().to_string();
    let hub = tokio::spawn(async move {
        let (mut s, _) = listener.accept().await.unwrap();
        assert!(matches!(read_frame(&mut s).await.unwrap(), Frame::Hello(_)));
        let welcome = Welcome {
            id: 2,
            host: 1,
            udp_token: 1,
            peers: Vec::new(),
        };
        write_frame(&mut s, &Frame::Welcome(welcome)).await.unwrap();
        let frame = Frame::Relay {
            peer: 1,
            kind: RelayKind::Msg,
            payload: br#"{"t":"split","n":7}"#.to_vec(),
        }
        .encode();
        // Half the length prefix, then half the body, with the companion's
        // once-a-second timer firing in each gap.
        for part in [&frame[..2], &frame[2..12], &frame[12..]] {
            s.write_all(part).await.unwrap();
            tokio::time::sleep(Duration::from_millis(1500)).await;
        }
        // Keep the connection open until the test is over.
        tokio::time::sleep(Duration::from_secs(10)).await;
    });

    let dir = tempfile::tempdir().unwrap();
    let _companion = join(dir.path(), &addr, None).await;
    let mut game = FakeGame::new(dir.path().to_path_buf(), "G");
    until(&mut [&mut game], "the split message", |g| {
        g[0].take("split").is_some()
    })
    .await;
    hub.abort();
}

/// The hello tells the hub whether its datagrams reach us: "no" from the first
/// one, so poses come over TCP at once, and "yes" as soon as an ack arrives.
#[tokio::test(flavor = "multi_thread")]
async fn the_udp_hello_says_whether_the_hub_is_heard() {
    use mistria_together::proto::{parse_udp, udp_packet, Welcome, UDP_ACK, UDP_HELLO};
    let port = common::free_port();
    let listener = tokio::net::TcpListener::bind(("127.0.0.1", port))
        .await
        .unwrap();
    let udp = tokio::net::UdpSocket::bind(("127.0.0.1", port))
        .await
        .unwrap();
    let tcp = tokio::spawn(async move {
        let (mut s, _) = listener.accept().await.unwrap();
        assert!(matches!(read_frame(&mut s).await.unwrap(), Frame::Hello(_)));
        let welcome = Welcome {
            id: 2,
            host: 1,
            udp_token: 5,
            peers: Vec::new(),
        };
        write_frame(&mut s, &Frame::Welcome(welcome)).await.unwrap();
        // Keep the connection open until the test is over.
        tokio::time::sleep(Duration::from_secs(20)).await;
    });

    let dir = tempfile::tempdir().unwrap();
    let _companion = join(dir.path(), &format!("127.0.0.1:{port}"), None).await;
    let mut game = FakeGame::new(dir.path().to_path_buf(), "G");
    let mut buf = [0u8; 2048];
    let deadline = Instant::now() + Duration::from_secs(10);
    let from = loop {
        game.pump();
        let wait = Duration::from_millis(16);
        if let Ok(got) = tokio::time::timeout(wait, udp.recv_from(&mut buf)).await {
            let (n, from) = got.unwrap();
            let pkt = parse_udp(&buf[..n]).unwrap();
            assert_eq!((pkt.kind, pkt.body), (UDP_HELLO, &[0u8][..]));
            break from;
        }
        assert!(Instant::now() < deadline, "no hello");
    };
    udp.send_to(&udp_packet(5, UDP_ACK, None, &[]), from)
        .await
        .unwrap();
    // Well before the next once-a-second hello.
    let (n, _) = tokio::time::timeout(Duration::from_millis(500), udp.recv_from(&mut buf))
        .await
        .expect("the first ack is answered at once")
        .unwrap();
    assert_eq!(parse_udp(&buf[..n]).unwrap().body, &[1]);
    tcp.abort();
}

/// A TCP proxy in front of the hub that can play a link hiccup: once the
/// counter is raised, nothing more from the hub reaches the connections open
/// at that moment, and the hub does not learn that the player gave them up.
/// Later connections work normally.
async fn flaky_proxy(hub: String) -> (String, Arc<AtomicU32>) {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap().to_string();
    let hiccups = Arc::new(AtomicU32::new(0));
    let count = hiccups.clone();
    tokio::spawn(async move {
        loop {
            let (player, _) = listener.accept().await.unwrap();
            let server = tokio::net::TcpStream::connect(&hub).await.unwrap();
            let born = count.load(Ordering::SeqCst);
            let (mut player_rd, mut player_wr) = player.into_split();
            let (mut server_rd, mut server_wr) = server.into_split();
            let up = count.clone();
            tokio::spawn(async move {
                let _ = tokio::io::copy(&mut player_rd, &mut server_wr).await;
                if up.load(Ordering::SeqCst) != born {
                    // The close is lost: the hub has to time the silence out.
                    tokio::time::sleep(Duration::from_secs(120)).await;
                }
            });
            let down = count.clone();
            tokio::spawn(async move {
                let mut buf = [0u8; 4096];
                while let Ok(n @ 1..) = server_rd.read(&mut buf).await {
                    if down.load(Ordering::SeqCst) == born
                        && player_wr.write_all(&buf[..n]).await.is_err()
                    {
                        break;
                    }
                }
            });
        }
    });
    (addr, hiccups)
}

/// A guest without a companion: takes a place, stays alive, reads everything.
/// The task ends when the hub closes the connection.
async fn raw_guest(addr: &str, name: &str) -> tokio::task::JoinHandle<()> {
    let mut stream = tokio::net::TcpStream::connect(addr).await.unwrap();
    let hello = Frame::Hello(Hello {
        wire: WIRE_VERSION,
        game_proto: 1,
        mod_version: "test".into(),
        name: name.into(),
        role: Role::Guest,
        password: None,
        host_key: None,
        farm_id: None,
        farm_name: None,
    });
    write_frame(&mut stream, &hello).await.unwrap();
    match read_frame(&mut stream).await.unwrap() {
        Frame::Welcome(_) => {}
        other => panic!("{name} should get in, got {other:?}"),
    }
    let (mut rd, mut wr) = stream.into_split();
    let pings = tokio::spawn(async move {
        loop {
            tokio::time::sleep(Duration::from_secs(2)).await;
            let ping = Frame::Ping { t: 0, rtt_ms: 0 };
            if write_frame(&mut wr, &ping).await.is_err() {
                break;
            }
        }
    });
    tokio::spawn(async move {
        while read_frame(&mut rd).await.is_ok() {}
        pings.abort();
    })
}

/// What `mt_farm_tick_fatal` in the mod acts on: it sends a farmhand back to
/// the title screen when this shows up.
fn refused_for_good(dir: &Path) -> bool {
    let link = link(dir);
    link["state"] == "error"
        && link["detail"]
            .as_str()
            .is_some_and(|d| d.contains("session is full"))
}

/// A full session, and a guest whose link hiccups: it comes back while the hub
/// still holds its old connection, and must get its place again instead of
/// being told for good that the session is full.
#[tokio::test(flavor = "multi_thread")]
async fn a_guest_returns_to_a_full_session_after_a_hiccup() {
    let tmp = tempfile::tempdir().unwrap();
    let (hd, gd) = (tmp.path().join("h"), tmp.path().join("g"));
    let mut h = FakeGame::new(hd.clone(), "Host");
    let mut g = FakeGame::new(gd.clone(), "Guest");
    let (_hc, addr) = host(&hd, None).await;
    until(&mut [&mut h], "host online", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    let (proxy, hiccups) = flaky_proxy(addr.clone()).await;
    let _gc = join(&gd, &proxy, None).await;
    until(&mut [&mut h, &mut g], "guest online", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    let mut others = Vec::new();
    for i in 2..MAX_PEERS {
        others.push(raw_guest(&addr, &format!("G{i}")).await);
    }
    g.inbox.clear();
    h.inbox.clear();

    hiccups.fetch_add(1, Ordering::SeqCst);
    let deadline = Instant::now() + Duration::from_secs(70);
    while !g.inbox.iter().any(|(_, d)| d["t"] == "welcome") {
        h.pump();
        g.pump();
        assert!(
            !refused_for_good(&gd),
            "the returning guest was refused for good: {}",
            link(&gd)
        );
        assert!(Instant::now() < deadline, "the guest never got back in");
        tokio::time::sleep(Duration::from_millis(16)).await;
    }
    assert!(g.take("bye").is_some(), "the game was told of the drop");
    g.send(-2, false, json!({ "t": "back" }));
    until(&mut [&mut h, &mut g], "traffic after the hiccup", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "back")
    })
    .await;
    assert!(
        others.iter().all(|o| !o.is_finished()),
        "nobody else was dropped"
    );
}

/// A newcomer to a full session is told at once, even under the name of a
/// player inside, and nobody makes room for it.
#[tokio::test(flavor = "multi_thread")]
async fn a_newcomer_to_a_full_session_is_refused_at_once() {
    let tmp = tempfile::tempdir().unwrap();
    let (hd, gd, ld) = (
        tmp.path().join("h"),
        tmp.path().join("g"),
        tmp.path().join("late"),
    );
    let mut h = FakeGame::new(hd.clone(), "Host");
    let mut g = FakeGame::new(gd.clone(), "Guest");
    let (_hc, addr) = host(&hd, None).await;
    until(&mut [&mut h], "host online", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    let _gc = join(&gd, &addr, None).await;
    until(&mut [&mut h, &mut g], "guest online", |gs| {
        gs[1].inbox.iter().any(|(_, d)| d["t"] == "welcome")
    })
    .await;
    let mut others = Vec::new();
    for i in 2..MAX_PEERS {
        others.push(raw_guest(&addr, &format!("G{i}")).await);
    }
    h.inbox.clear();

    // Same name, same machine as the guest inside.
    let mut late = FakeGame::new(ld.clone(), "Guest");
    late.sid = "late".into();
    let _lc = join(&ld, &addr, None).await;
    let asked = Instant::now();
    until(&mut [&mut h, &mut g, &mut late], "refusal", |gs| {
        refused_for_good(&gs[2].dir)
    })
    .await;
    assert!(asked.elapsed() < Duration::from_secs(5), "not at once");
    g.send(-2, false, json!({ "t": "still-here" }));
    until(&mut [&mut h, &mut g], "the guest inside", |gs| {
        gs[0].inbox.iter().any(|(_, d)| d["t"] == "still-here")
    })
    .await;
    assert!(h.take("leave").is_none(), "nobody was evicted");
    assert!(late.take("welcome").is_none());
    assert!(others.iter().all(|o| !o.is_finished()));
}
