//! Finding sessions on the local network.
//!
//! A hosting companion broadcasts a small UDP beacon once a second; every
//! companion listens for them and publishes what it hears to the game's menu,
//! so joining a friend in the same house is one click. (Broadcasts do not
//! cross the internet or a VPN such as Tailscale: there you type the address
//! once and it is remembered.)

use crate::bridge::{LanGame, SharedPublished};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::net::{Ipv4Addr, SocketAddr, SocketAddrV4};
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};
use tokio::net::UdpSocket;

pub const BEACON_PORT: u16 = 7778;

/// The beacon port. `MISTRIA_TOGETHER_BEACON_PORT` overrides it so parallel
/// test-rig workers on one machine do not hear each other's hosts.
pub fn beacon_port() -> u16 {
    std::env::var("MISTRIA_TOGETHER_BEACON_PORT")
        .ok()
        .and_then(|v| v.trim().parse::<u16>().ok())
        .filter(|p| *p != 0)
        .unwrap_or(BEACON_PORT)
}
const BEACON_MAGIC: &str = "mistria-together";

#[derive(Serialize, Deserialize)]
struct Beacon {
    app: String,
    /// Distinguishes hosts behind one address and lets us ignore ourselves.
    id: String,
    name: String,
    port: u16,
    players: u32,
    locked: bool,
    #[serde(default)]
    farm_id: String,
    #[serde(default)]
    farm: String,
}

fn reusable_socket(port: u16) -> std::io::Result<UdpSocket> {
    use socket2::{Domain, Protocol, Socket, Type};
    let socket = Socket::new(Domain::IPV4, Type::DGRAM, Some(Protocol::UDP))?;
    // Several companions on one machine (testing) must all hear beacons.
    socket.set_reuse_address(true)?;
    #[cfg(unix)]
    let _ = socket.set_reuse_port(true);
    socket.set_broadcast(true)?;
    socket.set_nonblocking(true)?;
    socket.bind(&SocketAddr::V4(SocketAddrV4::new(Ipv4Addr::UNSPECIFIED, port)).into())?;
    UdpSocket::from_std(socket.into())
}

/// Hosts remembered at once. Beacon ids are whatever a datagram says, so a
/// flood of them must not grow the list without end.
const MAX_HEARD: usize = 64;

/// Note a beacon. A new id is skipped while the list is full.
fn remember<T>(seen: &mut HashMap<String, T>, id: String, value: T) {
    if seen.len() < MAX_HEARD || seen.contains_key(&id) {
        seen.insert(id, value);
    }
}

/// Listen for beacons for as long as the companion runs.
pub async fn listen(published: SharedPublished, own_id: String) {
    let beacon = beacon_port();
    let socket = match reusable_socket(beacon) {
        Ok(s) => s,
        Err(e) => {
            // Port taken by something else: no discovery, everything else works.
            crate::log!("nearby-game discovery is off (cannot listen on UDP {beacon}: {e})");
            return;
        }
    };
    let mut seen: HashMap<String, (LanGame, Instant)> = HashMap::new();
    let mut buf = [0u8; 1024];
    let mut tick = tokio::time::interval(Duration::from_secs(1));
    loop {
        tokio::select! {
            res = socket.recv_from(&mut buf) => {
                let Ok((n, from)) = res else { continue };
                let Ok(b) = serde_json::from_slice::<Beacon>(&buf[..n]) else { continue };
                if b.app != BEACON_MAGIC || b.id == own_id || b.name.len() > 64 || b.farm.len() > 64 || b.farm_id.len() > 32 { continue; }
                let addr = if b.port == crate::proto::default_port() { from.ip().to_string() } else { format!("{}:{}", from.ip(), b.port) };
                remember(&mut seen, b.id, (LanGame { name: b.name, addr, players: b.players, locked: b.locked, farm_id: b.farm_id, farm: b.farm }, Instant::now()));
            }
            _ = tick.tick() => {
                seen.retain(|_, (_, at)| at.elapsed() < Duration::from_secs(4));
                let mut list: Vec<LanGame> = seen.values().map(|(g, _)| g.clone()).collect();
                list.sort_by(|a, b| a.name.cmp(&b.name).then(a.addr.cmp(&b.addr)));
                list.truncate(8);
                let mut p = published.lock().unwrap();
                if p.lan != list { p.lan = list; }
            }
        }
    }
}

/// Where a beacon goes to reach the companions on this machine. On Linux a
/// plain loopback datagram reaches only one of the sockets sharing the port;
/// the loopback broadcast reaches them all.
#[cfg(target_os = "linux")]
const LOCAL_TARGET: Ipv4Addr = Ipv4Addr::new(127, 255, 255, 255);
#[cfg(not(target_os = "linux"))]
const LOCAL_TARGET: Ipv4Addr = Ipv4Addr::LOCALHOST;

/// Announce a hosted session until the returned task is aborted.
pub fn announce(
    id: String,
    name: String,
    port: u16,
    locked: bool,
    farm: (String, String),
    players: Arc<AtomicU32>,
) -> tokio::task::JoinHandle<()> {
    tokio::spawn(async move {
        let Ok(socket) = reusable_socket(0) else {
            return;
        };
        let mut tick = tokio::time::interval(Duration::from_secs(1));
        let mut ticks: u64 = 0;
        let mut targets: Vec<Ipv4Addr> = Vec::new();
        let beacon_port = beacon_port();
        loop {
            tick.tick().await;
            let beacon = Beacon {
                app: BEACON_MAGIC.into(),
                id: id.clone(),
                name: name.clone(),
                port,
                players: players.load(Ordering::Relaxed),
                locked,
                farm_id: farm.0.clone(),
                farm: farm.1.clone(),
            };
            let Ok(bytes) = serde_json::to_vec(&beacon) else {
                continue;
            };
            let _ = socket
                .send_to(&bytes, (Ipv4Addr::BROADCAST, beacon_port))
                .await;
            // 255.255.255.255 leaves through whichever interface the system
            // picks (often a VPN): also try the local network's own broadcast.
            if ticks.is_multiple_of(30) {
                targets = broadcast_targets().await;
            }
            ticks += 1;
            for bcast in &targets {
                let _ = socket.send_to(&bytes, (*bcast, beacon_port)).await;
            }
            // Also reach other companions on this very machine.
            let _ = socket.send_to(&bytes, (LOCAL_TARGET, beacon_port)).await;
        }
    })
}

/// The address the system would use to reach the local network (no packet is sent).
fn local_lan_ip() -> Option<Ipv4Addr> {
    let socket = std::net::UdpSocket::bind("0.0.0.0:0").ok()?;
    socket.connect("192.0.2.1:9").ok()?;
    match socket.local_addr().ok()?.ip() {
        std::net::IpAddr::V4(ip) if !ip.is_unspecified() && !ip.is_loopback() => Some(ip),
        _ => None,
    }
}

/// Broadcast addresses of every network this machine is on: read from `ip`
/// (Linux), else the /24 guess for the default network.
async fn broadcast_targets() -> Vec<Ipv4Addr> {
    let listed = tokio::task::spawn_blocking(|| {
        std::process::Command::new("ip")
            .args(["-4", "-o", "addr", "show"])
            .output()
    })
    .await;
    if let Ok(Ok(out)) = listed {
        let found = parse_broadcasts(&String::from_utf8_lossy(&out.stdout));
        if !found.is_empty() {
            return found;
        }
    }
    lan_broadcast().into_iter().collect()
}

/// The `brd <addr>` entries of `ip -4 -o addr show` output, without duplicates.
fn parse_broadcasts(text: &str) -> Vec<Ipv4Addr> {
    let mut out: Vec<Ipv4Addr> = Vec::new();
    for line in text.lines() {
        let mut words = line.split_whitespace();
        while let Some(w) = words.next() {
            if w == "brd" {
                if let Some(ip) = words.next().and_then(|a| a.parse::<Ipv4Addr>().ok()) {
                    if !out.contains(&ip) {
                        out.push(ip);
                    }
                }
            }
        }
    }
    out
}

/// The directed broadcast of the machine's local network, assuming a /24.
fn lan_broadcast() -> Option<Ipv4Addr> {
    local_lan_ip().map(broadcast_of)
}

fn broadcast_of(ip: Ipv4Addr) -> Ipv4Addr {
    let o = ip.octets();
    Ipv4Addr::new(o[0], o[1], o[2], 255)
}

#[cfg(test)]
mod heard_tests {
    use super::{remember, MAX_HEARD};
    use std::collections::HashMap;

    #[test]
    fn a_flood_of_ids_is_bounded() {
        let mut seen = HashMap::new();
        for n in 0..1000 {
            remember(&mut seen, n.to_string(), n);
        }
        assert_eq!(seen.len(), MAX_HEARD);
        // Hosts already listed are still refreshed.
        remember(&mut seen, "0".into(), 7);
        assert_eq!(seen["0"], 7);
    }
}

#[cfg(test)]
mod broadcast_tests {
    use super::{broadcast_of, parse_broadcasts};
    use std::net::Ipv4Addr;

    #[test]
    fn broadcasts_are_read_from_ip_output() {
        let text = "1: lo    inet 127.0.0.1/8 scope host lo\\       valid_lft forever\n\
                    2: eth0    inet 10.0.0.5/24 brd 10.0.0.255 scope global eth0\\       valid_lft 1sec\n\
                    3: wlan0    inet 10.0.0.9/24 brd 10.0.0.255 scope global wlan0\\\n\
                    4: vpn0    inet 172.16.1.2/24 brd 172.16.1.255 scope global vpn0\\\n\
                    5: ts0    inet 100.64.0.1/32 scope global ts0\\\n";
        assert_eq!(
            parse_broadcasts(text),
            vec![Ipv4Addr::new(10, 0, 0, 255), Ipv4Addr::new(172, 16, 1, 255)]
        );
        assert!(parse_broadcasts("").is_empty());
    }

    #[test]
    fn broadcast_is_the_slash_24() {
        assert_eq!(
            broadcast_of(Ipv4Addr::new(192, 168, 1, 23)),
            Ipv4Addr::new(192, 168, 1, 255)
        );
        assert_eq!(
            broadcast_of(Ipv4Addr::new(10, 0, 5, 9)),
            Ipv4Addr::new(10, 0, 5, 255)
        );
    }
}

#[cfg(all(test, target_os = "linux"))]
mod local_beacon_tests {
    use super::{reusable_socket, LOCAL_TARGET};
    use std::time::Duration;

    /// A firewall may drop the network broadcasts, so the local copy alone has
    /// to reach every companion listening on this machine, not just one.
    #[tokio::test]
    async fn every_local_listener_hears_the_local_beacon() {
        let first = reusable_socket(0).unwrap();
        let port = first.local_addr().unwrap().port();
        let second = reusable_socket(port).unwrap();
        let sender = reusable_socket(0).unwrap();
        for _ in 0..8 {
            sender.send_to(b"x", (LOCAL_TARGET, port)).await.unwrap();
            for listener in [&first, &second] {
                let mut buf = [0u8; 4];
                tokio::time::timeout(Duration::from_secs(1), listener.recv_from(&mut buf))
                    .await
                    .expect("a local listener missed the beacon")
                    .unwrap();
            }
        }
    }
}
