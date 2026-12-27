// SPDX-License-Identifier: GPL-3.0-or-later
//! The hub's refusal paths, driven with raw frames.
use mistria_together::hub::{Hub, HubConfig};
use mistria_together::proto::{read_frame, write_frame, Frame, Hello, Role, WIRE_VERSION};
use std::net::SocketAddr;
use std::time::Duration;
use tokio::net::{TcpStream, UdpSocket};

fn hello(role: Role, name: &str, password: Option<&str>, key: Option<&str>) -> Hello {
    Hello {
        wire: WIRE_VERSION,
        game_proto: 1,
        mod_version: "test".into(),
        name: name.into(),
        role,
        password: password.map(String::from),
        host_key: key.map(String::from),
        farm_id: None,
        farm_name: None,
    }
}

async fn start(password: Option<&str>) -> (Hub, SocketAddr) {
    let hub = Hub::start(
        SocketAddr::from(([127, 0, 0, 1], 0)),
        HubConfig {
            password: password.map(String::from),
            host_key: Some("key".into()),
        },
    )
    .await
    .unwrap();
    let addr = hub.tcp_addr;
    (hub, addr)
}

/// Send a Hello and return the reason of the Bye the hub answers with.
async fn refused(addr: SocketAddr, h: Hello) -> String {
    let mut s = TcpStream::connect(addr).await.unwrap();
    write_frame(&mut s, &Frame::Hello(h)).await.unwrap();
    match read_frame(&mut s).await.unwrap() {
        Frame::Bye { reason } => reason,
        other => panic!("expected a refusal, got {other:?}"),
    }
}

#[tokio::test]
async fn wrong_password_is_refused() {
    let (_hub, addr) = start(Some("secret")).await;
    let reason = refused(addr, hello(Role::Host, "H", Some("nope"), Some("key"))).await;
    assert!(reason.contains("wrong password"), "{reason}");
}

#[tokio::test]
async fn protocol_mismatch_is_refused() {
    let (_hub, addr) = start(None).await;
    let mut h = hello(Role::Host, "H", None, Some("key"));
    h.wire = WIRE_VERSION + 1;
    let reason = refused(addr, h).await;
    assert!(reason.contains("version mismatch"), "{reason}");
}

#[tokio::test]
async fn guest_without_host_and_foreign_host_are_refused() {
    let (_hub, addr) = start(None).await;
    let reason = refused(addr, hello(Role::Guest, "G", None, None)).await;
    assert!(reason.contains("host is not in the game"), "{reason}");
    let reason = refused(addr, hello(Role::Host, "H", None, Some("other"))).await;
    assert!(reason.contains("started this session"), "{reason}");
}

async fn host_in(hub_addr: SocketAddr, password: Option<&str>) -> TcpStream {
    let mut s = TcpStream::connect(hub_addr).await.unwrap();
    let mut h = hello(Role::Host, "H", password, Some("key"));
    h.farm_id = Some("42".into());
    h.farm_name = Some("Sunny Farm".into());
    write_frame(&mut s, &Frame::Hello(h)).await.unwrap();
    match read_frame(&mut s).await.unwrap() {
        Frame::Welcome(_) => s,
        other => panic!("expected a welcome, got {other:?}"),
    }
}

async fn query(addr: SocketAddr) -> mistria_together::proto::Info {
    let mut s = TcpStream::connect(addr).await.unwrap();
    write_frame(&mut s, &Frame::Query { password: None })
        .await
        .unwrap();
    match read_frame(&mut s).await.unwrap() {
        Frame::Info(i) => i,
        other => panic!("expected info, got {other:?}"),
    }
}

#[tokio::test]
async fn query_hides_names_only_for_locked_sessions() {
    let (_open_hub, open_addr) = start(None).await;
    let _open_host = host_in(open_addr, None).await;
    let open = query(open_addr).await;
    assert_eq!(open.farm_id, "42");
    assert_eq!(open.farm_name, "Sunny Farm");
    assert!(!open.locked);

    let (_locked_hub, locked_addr) = start(Some("secret")).await;
    let _locked_host = host_in(locked_addr, Some("secret")).await;
    let locked = query(locked_addr).await;
    assert_eq!(
        locked.farm_id, "42",
        "the id is still needed to find the farmhand save"
    );
    assert_eq!(locked.farm_name, "");
    assert_eq!(locked.host_name, "");
    assert!(locked.locked);
}

#[tokio::test]
async fn oversized_first_frame_is_dropped() {
    use tokio::io::AsyncWriteExt;
    let (_hub, addr) = start(None).await;
    let mut s = TcpStream::connect(addr).await.unwrap();
    // A stranger announces a 100 KB first frame: the hub hangs up instead of reading it.
    s.write_all(&(100_000u32).to_be_bytes()).await.unwrap();
    assert!(read_frame(&mut s).await.is_err());
}

/// 1.5: a query that brings a password is checked, so a wrong password is
/// refused before the player enters any world, and the right one shows names.
#[tokio::test]
async fn query_with_a_password_is_checked() {
    let (_hub, addr) = start(Some("secret")).await;
    let _host = host_in(addr, Some("secret")).await;

    let mut s = TcpStream::connect(addr).await.unwrap();
    write_frame(
        &mut s,
        &Frame::Query {
            password: Some("wrong".into()),
        },
    )
    .await
    .unwrap();
    match read_frame(&mut s).await.unwrap() {
        Frame::Bye { reason } => assert!(reason.contains("wrong password"), "{reason}"),
        other => panic!("expected a refusal, got {other:?}"),
    }

    let mut s = TcpStream::connect(addr).await.unwrap();
    write_frame(
        &mut s,
        &Frame::Query {
            password: Some("secret".into()),
        },
    )
    .await
    .unwrap();
    match read_frame(&mut s).await.unwrap() {
        Frame::Info(i) => {
            assert!(i.locked);
            assert_eq!(
                i.farm_name, "Sunny Farm",
                "the right password shows the names"
            );
        }
        other => panic!("expected info, got {other:?}"),
    }
}

/// Wrong passwords are answered slowly, and the connections waiting for that
/// answer count against the limit on strangers: guessing cannot be sped up by
/// opening more of them (S6).
#[tokio::test]
async fn parallel_password_guesses_are_limited() {
    let (_hub, addr) = start(Some("secret")).await;
    let mut waiting = Vec::new();
    for _ in 0..64 {
        let mut s = TcpStream::connect(addr).await.unwrap();
        let guess = hello(Role::Host, "H", Some("nope"), Some("key"));
        write_frame(&mut s, &Frame::Hello(guess)).await.unwrap();
        waiting.push(s);
    }
    tokio::time::sleep(std::time::Duration::from_millis(200)).await;
    let mut one_more = TcpStream::connect(addr).await.unwrap();
    let guess = hello(Role::Host, "H", Some("nope"), Some("key"));
    let _ = write_frame(&mut one_more, &Frame::Hello(guess)).await;
    assert!(
        read_frame(&mut one_more).await.is_err(),
        "the 65th guess is not even looked at"
    );
}

/// What `mistria-together relay` runs: no host key, so any companion can host.
async fn relay(password: Option<&str>) -> (Hub, SocketAddr) {
    let hub = Hub::start(
        SocketAddr::from(([127, 0, 0, 1], 0)),
        HubConfig {
            password: password.map(String::from),
            host_key: None,
        },
    )
    .await
    .unwrap();
    let addr = hub.tcp_addr;
    (hub, addr)
}

/// V10: a farm's password counts on a relay that has none of its own.
#[tokio::test]
async fn a_relay_enforces_the_farms_password() {
    let (_hub, addr) = relay(None).await;
    let host = host_in(addr, Some("secret")).await;
    for password in [None, Some("nope")] {
        let reason = refused(addr, hello(Role::Guest, "G", password, None)).await;
        assert!(reason.contains("wrong password"), "{password:?}: {reason}");
    }
    let info = query(addr).await;
    assert!(info.locked, "the farm is reported as locked");
    assert_eq!(info.farm_name, "");
    let mut guest = TcpStream::connect(addr).await.unwrap();
    let h = hello(Role::Guest, "G", Some("secret"), None);
    write_frame(&mut guest, &Frame::Hello(h)).await.unwrap();
    assert!(matches!(
        read_frame(&mut guest).await.unwrap(),
        Frame::Welcome(_)
    ));

    // The password leaves with its host: the next farm on the relay has none.
    drop(host);
    drop(guest);
    tokio::time::sleep(std::time::Duration::from_millis(300)).await;
    let _open = host_in(addr, None).await;
    assert!(!query(addr).await.locked);
}

/// A relay with its own password asks a host for that one, and says so.
#[tokio::test]
async fn a_relays_own_password_is_named_when_a_host_misses_it() {
    let (_hub, addr) = relay(Some("relaypw")).await;
    let reason = refused(addr, hello(Role::Host, "H", Some("farmpw"), None)).await;
    assert!(reason.contains("wrong password"), "{reason}");
    assert!(reason.contains("relay"), "{reason}");
}

/// X45: the ninth player is turned away, and the eight inside are unharmed.
#[tokio::test]
async fn a_full_session_refuses_the_next_player() {
    use mistria_together::proto::MAX_PEERS;
    let (_hub, addr) = start(None).await;
    let mut inside = vec![host_in(addr, None).await];
    for i in 1..MAX_PEERS {
        let mut s = TcpStream::connect(addr).await.unwrap();
        let h = hello(Role::Guest, &format!("G{i}"), None, None);
        write_frame(&mut s, &Frame::Hello(h)).await.unwrap();
        match read_frame(&mut s).await.unwrap() {
            Frame::Welcome(_) => inside.push(s),
            other => panic!("guest {i} should get in, got {other:?}"),
        }
    }
    let reason = refused(addr, hello(Role::Guest, "Late", None, None)).await;
    assert!(reason.contains("full"), "{reason}");
}

/// X45: a guest that stops reading is dropped once its queue passes the
/// limit, and the host is told it left.
#[tokio::test]
async fn a_peer_that_stops_reading_is_dropped() {
    use mistria_together::proto::RelayKind;
    let (_hub, addr) = start(None).await;
    let mut host = host_in(addr, None).await;
    let mut slow = TcpStream::connect(addr).await.unwrap();
    write_frame(
        &mut slow,
        &Frame::Hello(hello(Role::Guest, "Slow", None, None)),
    )
    .await
    .unwrap();
    let guest_id = match read_frame(&mut slow).await.unwrap() {
        Frame::Welcome(w) => w.id,
        other => panic!("expected a welcome, got {other:?}"),
    };
    // `slow` never reads again. 1 MB frames pass the 96 MB limit quickly.
    let payload = vec![7u8; 1024 * 1024];
    let sender = tokio::spawn(async move {
        for _ in 0..130 {
            let f = Frame::Relay {
                peer: guest_id,
                kind: RelayKind::Msg,
                payload: payload.clone(),
            };
            if write_frame(&mut host, &f).await.is_err() {
                break;
            }
        }
        host
    });
    let mut host = sender.await.unwrap();
    let gone = tokio::time::timeout(std::time::Duration::from_secs(20), async {
        loop {
            match read_frame(&mut host).await.unwrap() {
                Frame::PeerLeft { id } if id == guest_id => return,
                _ => {}
            }
        }
    })
    .await;
    assert!(gone.is_ok(), "the host was told the slow guest left");
    drop(slow);
    drop(host);
}

/// Where only hub-to-player datagrams are lost, the hub still hears the player.
/// The player says so in its hello, and then gets poses over TCP.
#[tokio::test]
async fn poses_go_over_tcp_to_a_player_who_gets_no_udp() {
    use mistria_together::proto::{
        parse_udp, udp_packet, RelayKind, TO_ALL, UDP_ACK, UDP_HELLO, UDP_RELAY,
    };
    let (_hub, addr) = start(None).await;
    let mut host = host_in(addr, None).await;
    let mut guest = TcpStream::connect(addr).await.unwrap();
    let h = hello(Role::Guest, "Deaf", None, None);
    write_frame(&mut guest, &Frame::Hello(h)).await.unwrap();
    let token = match read_frame(&mut guest).await.unwrap() {
        Frame::Welcome(w) => w.udp_token,
        other => panic!("expected a welcome, got {other:?}"),
    };
    let udp = UdpSocket::bind("127.0.0.1:0").await.unwrap();
    udp.connect(addr).await.unwrap();

    // No body is an older companion: UDP, as before.
    for (body, over_udp) in [(&[0u8][..], false), (&[1], true), (&[], true)] {
        let mut buf = [0u8; 2048];
        udp.send(&udp_packet(token, UDP_HELLO, None, body))
            .await
            .unwrap();
        let n = udp.recv(&mut buf).await.unwrap();
        assert_eq!(parse_udp(&buf[..n]).unwrap().kind, UDP_ACK);
        let pose = Frame::Relay {
            peer: TO_ALL,
            kind: RelayKind::Unreliable,
            payload: b"{}".to_vec(),
        };
        write_frame(&mut host, &pose).await.unwrap();
        let got = tokio::time::timeout(Duration::from_secs(3), async {
            tokio::select! {
                r = udp.recv(&mut buf) => {
                    r.unwrap();
                    assert_eq!(buf[12], UDP_RELAY);
                    true
                }
                // Past the hub's ping statistics, which come on their own.
                _ = async {
                    while !matches!(read_frame(&mut guest).await.unwrap(), Frame::Relay { .. }) {}
                } => false,
            }
        })
        .await
        .expect("the pose arrives");
        assert_eq!(got, over_udp, "hello body {body:?}");
    }
}

/// Hosting again right after stopping: what still holds the port for a moment
/// must not make the new session fail.
#[tokio::test(flavor = "multi_thread")]
async fn hosting_waits_for_a_port_that_is_being_released() {
    // A number whose TCP side is free too: Windows' own services hold some.
    let (held, addr) = loop {
        let udp = tokio::net::UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let addr = udp.local_addr().unwrap();
        if tokio::net::TcpListener::bind(addr).await.is_ok() {
            break (udp, addr);
        }
    };
    let release = tokio::spawn(async move {
        tokio::time::sleep(Duration::from_millis(500)).await;
        drop(held);
    });
    let cfg = HubConfig {
        password: None,
        host_key: None,
    };
    let hub = Hub::start(addr, cfg).await.expect("the port came free");
    assert_eq!(hub.tcp_addr, addr);
    release.await.unwrap();
}
