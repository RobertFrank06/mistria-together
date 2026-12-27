//! The tunnel (hub connections over a message network) with a stand-in for
//! Steam: real hub, real sockets, no Steam.

use mistria_together::hub::{Hub, HubConfig};
use mistria_together::proto::*;
use mistria_together::tunnel::{Event, Sent, Tunnel, Wire};
use std::net::SocketAddr;
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::Arc;
use std::time::Duration;
use tokio::net::{TcpStream, UdpSocket};
use tokio::sync::mpsc::{unbounded_channel, UnboundedSender};

const HOST: u64 = 1;
const GUEST: u64 = 2;

/// Hands messages to the other side; every third reliable one is refused as
/// "too much waiting" first, as Steam does on a slow line.
struct FakeWire {
    me: u64,
    other: UnboundedSender<Event>,
    n: AtomicU32,
}

impl Wire for FakeWire {
    fn send(&self, _to: u64, reliable: bool, data: &[u8]) -> Sent {
        if reliable && self.n.fetch_add(1, Ordering::Relaxed).is_multiple_of(3) {
            return Sent::Full;
        }
        let event = Event::Message {
            from: self.me,
            reliable,
            data: data.to_vec(),
        };
        match self.other.send(event) {
            Ok(()) => Sent::Ok,
            Err(_) => Sent::Gone,
        }
    }
}

struct Pair {
    host: Arc<Tunnel>,
    guest: Arc<Tunnel>,
    to_host: UnboundedSender<Event>,
}

fn pair() -> Pair {
    let (to_host, host_events) = unbounded_channel();
    let (to_guest, guest_events) = unbounded_channel();
    let wire = |me, other: &UnboundedSender<Event>| {
        Arc::new(FakeWire {
            me,
            other: other.clone(),
            n: AtomicU32::new(0),
        })
    };
    Pair {
        host: Tunnel::start(wire(HOST, &to_guest), host_events),
        guest: Tunnel::start(wire(GUEST, &to_host), guest_events),
        to_host,
    }
}

async fn hub() -> Hub {
    let cfg = HubConfig {
        password: None,
        host_key: None,
    };
    Hub::start(SocketAddr::from(([127, 0, 0, 1], 0)), cfg)
        .await
        .unwrap()
}

async fn join(addr: SocketAddr, name: &str, role: Role) -> (TcpStream, Welcome) {
    let mut stream = TcpStream::connect(addr).await.unwrap();
    let hello = Frame::Hello(Hello {
        wire: WIRE_VERSION,
        game_proto: 1,
        mod_version: "t".into(),
        name: name.into(),
        role,
        password: None,
        host_key: None,
        farm_id: Some("1".into()),
        farm_name: Some("Farm".into()),
    });
    write_frame(&mut stream, &hello).await.unwrap();
    match next(&mut stream).await {
        Frame::Welcome(w) => (stream, w),
        other => panic!("no welcome: {other:?}"),
    }
}

async fn next(stream: &mut TcpStream) -> Frame {
    tokio::time::timeout(Duration::from_secs(10), read_frame(stream))
        .await
        .expect("a frame in time")
        .expect("a frame")
}

/// Frames until a relayed one comes: its payload.
async fn relayed(stream: &mut TcpStream) -> Vec<u8> {
    loop {
        if let Frame::Relay { payload, .. } = next(stream).await {
            return payload;
        }
    }
}

async fn datagram(socket: &UdpSocket) -> (u8, Vec<u8>) {
    let mut buf = [0u8; 2048];
    let n = tokio::time::timeout(Duration::from_secs(5), socket.recv(&mut buf))
        .await
        .expect("a datagram in time")
        .unwrap();
    let pkt = parse_udp(&buf[..n]).expect("one of ours");
    (pkt.kind, pkt.body.to_vec())
}

#[tokio::test(flavor = "multi_thread")]
async fn a_farmhand_plays_through_the_tunnel() {
    let hub = hub().await;
    let p = pair();
    p.host.host(Some(hub.tcp_addr.port()));
    let (mut host, host_welcome) = join(hub.tcp_addr, "Host", Role::Host).await;
    let gate = p.guest.gate(HOST).await.unwrap();
    assert_eq!(
        gate,
        p.guest.gate(HOST).await.unwrap(),
        "one gate per player"
    );
    let (mut guest, welcome) = join(gate, "Guest", Role::Guest).await;

    // A world is much larger than one message, both ways, in order.
    for up in [true, false] {
        let (from, to) = if up {
            (&mut guest, &mut host)
        } else {
            (&mut host, &mut guest)
        };
        let world: Vec<u8> = (0..900_000u32)
            .map(|i| (i.wrapping_mul(31) >> 3) as u8 ^ u8::from(up))
            .collect();
        let frame = Frame::Relay {
            peer: TO_ALL,
            kind: RelayKind::Msg,
            payload: world.clone(),
        };
        let (sent, got) = tokio::join!(write_frame(from, &frame), relayed(to));
        sent.unwrap();
        assert!(got == world, "the world arrives whole");
    }

    // Datagrams (movement) pass both ways: the hub answers a hello, and the
    // host's movement reaches the farmhand.
    let near = UdpSocket::bind("127.0.0.1:0").await.unwrap();
    let far = UdpSocket::bind("127.0.0.1:0").await.unwrap();
    for (socket, addr, token) in [
        (&far, gate, welcome.udp_token),
        (&near, hub.tcp_addr, host_welcome.udp_token),
    ] {
        let hello = udp_packet(token, UDP_HELLO, None, &[1]);
        socket.send_to(&hello, addr).await.unwrap();
        assert_eq!(datagram(socket).await.0, UDP_ACK);
    }
    let step = udp_packet(host_welcome.udp_token, UDP_RELAY, Some(TO_ALL), b"step");
    near.send_to(&step, hub.tcp_addr).await.unwrap();
    let (kind, body) = datagram(&far).await;
    assert_eq!(kind, UDP_RELAY);
    assert!(body.ends_with(b"step"));

    // Leaving is noticed on the other side at once.
    drop(guest);
    loop {
        if let Frame::PeerLeft { id, .. } = next(&mut host).await {
            assert_eq!(id, welcome.id);
            break;
        }
    }
}

#[tokio::test(flavor = "multi_thread")]
async fn nobody_gets_in_while_no_farm_is_open() {
    let hub = hub().await;
    let p = pair();
    let gate = p.guest.gate(HOST).await.unwrap();
    let ended = |mut s: TcpStream| async move {
        let _ = write_frame(&mut s, &Frame::Query { password: None }).await;
        tokio::time::timeout(Duration::from_secs(5), read_frame(&mut s))
            .await
            .expect("told at once, not after a timeout")
            .is_err()
    };
    assert!(ended(TcpStream::connect(gate).await.unwrap()).await);

    // The same gate works once the farm is open, and ends when it closes.
    p.host.host(Some(hub.tcp_addr.port()));
    let (_h, _) = join(hub.tcp_addr, "Host", Role::Host).await;
    let (mut guest, _) = join(gate, "Guest", Role::Guest).await;
    p.host.host(None);
    let gone = async { while read_frame(&mut guest).await.is_ok() {} };
    tokio::time::timeout(Duration::from_secs(5), gone)
        .await
        .expect("the farmhand is let go");
}

#[tokio::test(flavor = "multi_thread")]
async fn a_player_steam_lost_is_gone() {
    let hub = hub().await;
    let p = pair();
    p.host.host(Some(hub.tcp_addr.port()));
    let (mut host, _) = join(hub.tcp_addr, "Host", Role::Host).await;
    let gate = p.guest.gate(HOST).await.unwrap();
    let (_guest, welcome) = join(gate, "Guest", Role::Guest).await;
    p.to_host.send(Event::Lost(GUEST)).unwrap();
    loop {
        if let Frame::PeerLeft { id, .. } = next(&mut host).await {
            assert_eq!(id, welcome.id);
            break;
        }
    }
}
