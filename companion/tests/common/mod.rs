//! Helpers shared by the test files.

use std::net::{TcpListener, UdpSocket};
use std::sync::atomic::{AtomicU16, Ordering};

/// A port free for TCP and UDP that stays free until the caller binds it.
/// Asking the system for one (port 0) and closing it does not work: the number
/// goes back to the range outgoing connections are numbered from (32768 and up
/// on Linux, 49152 and up elsewhere), where a test running beside this one can
/// take it. This one is below that range and handed out once per process.
pub fn free_port() -> u16 {
    static NEXT: AtomicU16 = AtomicU16::new(0);
    let start = (std::process::id() % 100) as u16 * 100;
    loop {
        let port = 20000 + (start + NEXT.fetch_add(1, Ordering::Relaxed)) % 10000;
        if TcpListener::bind(("0.0.0.0", port)).is_ok()
            && UdpSocket::bind(("0.0.0.0", port)).is_ok()
        {
            return port;
        }
    }
}
