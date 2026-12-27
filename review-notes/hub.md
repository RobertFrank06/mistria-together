# Companion networking review (hub.rs, client.rs, proto.rs, blob.rs)

Branch improve/smooth-multiplayer at e454de5. Found by reading the code; nothing was run.

## H1. Relay host: several joiners re-request snapshots that are still queued, and the upload snowballs

Where: `companion/src/client.rs:606-620` (one unbounded `blob_q`, sent strictly one after another);
`mod/mt/gml/MtSync.gml:2024-2027` (guest asks again every 600 frames unless a `coming` arrived);
`MtSync.gml:1938-1948` (host refuses only while the job is queued or being built, or 300 frames after it *started*).

Steps: host through a relay with a slow upload; 2 or more farmhands join together (all of them after the host
reconnects, for example). The host builds one job per guest and hands each to the companion, which uploads them in
series. A guest whose copy waits behind others receives nothing, so no `coming`; after 10 s it sends `wreq`. The
host's job finished long ago, so it builds and queues another copy. With 7 guests and 16 s per copy (2 MB at
1 Mbit/s) the waiting guests add copies far faster than they drain.

Effect: joining takes minutes; the host's upload stays saturated long after everyone is in (each extra copy is
sent, and as it has a higher `snap` the guest loads the world again). Host messages lag meanwhile (H4).
Direct hosting is not affected (the upload to the local hub is instant; guests' queues fill in parallel).

Minimal fix: in the blob sender, keep the pending requests in a list and let a new request with the same
(`to`, `kind`) replace the waiting one in place (delete the old `blob_out_` file). The place in line is kept, so
there is at most one extra copy. The alternative is telling the host game when a transfer has been sent and
ignoring `wreq` until then.

Test idea: client-level test with a hub behind a throttled proxy, two queued requests for one peer while a first
transfer is in flight: only the newest must reach that peer. Rig: 3 players through a relay with a throttled host.

Confidence: medium-high (both halves read; size of the effect depends on snapshot size and upload speed).

## H2. A link that dies silently during a relay upload freezes the host's companion for as long as TCP keeps trying

Where: `companion/src/client.rs:777` (`tx.send(frame).await` inside the select arm), writer task at
`client.rs:577-585` (`write_all` with no time limit), silence check only in the tick arm (`client.rs:793`).

Steps: host through a relay; while a world is uploading (or once 256 frames are queued) the connection dies
without FIN/RST (Wi-Fi/cable out, NAT entry dropped). The writer blocks in `write_all`, the 256-slot queue stays
full, the next reliable game message blocks the main loop, and nothing else runs: no 30 s silence check, no
`from_bridge` (so "Off" / quitting in the game is ignored), no status update.

Effect: the game keeps showing "hosting" with no connection; the menu does nothing; no reconnect until the OS
gives up on the socket (about 15 minutes on Linux; if the link returns, at the next retransmission, up to about
2 minutes later). Windows gives up much sooner. The relay has dropped the host after 35 s, so the guests are gone.

Minimal fix: put a time limit on writer progress (as the hub does): `tokio::time::timeout(SILENCE_LIMIT,
wr.write_all(chunk))` in the writer and break on expiry (`rx` drops, the blocked `send` fails, `Lost`). Write in
chunks so a slow but moving link is not cut.

Test idea: in `tests/session.rs`, a proxy that stops reading in both directions (keeps the sockets open) during a
large blob from a relay host, then `control.json` mode off: `link.json` must reach idle within about 35 s.

Confidence: high for the blocking; medium for the durations (OS dependent).

## H3. Choosing "stop hosting" races the hub shutdown: guests are often not told "the host left"

Where: `companion/src/client.rs:808-830` (abort writer/reader, return), `client.rs:256` (`None => hub = None`
right away), `companion/src/hub.rs:206-217` (`stop` clears the peers, no `Bye`).

Steps: direct host picks Off (or Join) in the menu with a guest connected. The goodbye is only sent by the host's
own `serve` task when it reads the host socket's EOF. The client loop drops the hub a moment after `abort()`
(which itself closes the socket only later), so `Hub::stop` usually empties `peers` first; `remove_peer` then
finds no host and no peers. The guests' queues just close.

Effect: farmhands see "Connection lost, trying again" instead of "host left"; `farm_state.host_left` stays false,
so the "The host is gone" notice comes only after 30 s (`MtFarm.gml:610`), and their companions keep retrying.
(Going to the title is fine: the hub stays.) Related and smaller: in `serve`, a guest with more than 2 s of queued
data when the host leaves has its writer aborted (`hub.rs:611`) and loses that `Bye` too.

Minimal fix: in `Hub::stop`, before `peers.clear()`, push `Frame::Bye { reason: "the host left" }` to every peer
except the host; the writers drain it before they shut down.

Test idea: `tests/session.rs`: host + guest, write `control.json` mode off for the host, assert the guest's `bye`
reason is "the host left" (the existing test uses `ready = false`, which keeps the hub).

Confidence: medium-high (the order is a task race; not run).

## H4. Relay host: everything the host says waits behind up to 4 MB of queued snapshot

Where: `companion/src/client.rs:577` (`mpsc::channel(256)`) with 16 KB chunks (`blob.rs:21`).

Steps: host through a relay with a slow upload, a farmhand joins (or the morning snapshot goes out). The blob
sender keeps all 256 slots full; a game message queues behind about 4 MB (or the whole transfer, if smaller).
Pings and TCP-fallback poses use `try_send` and are dropped for the whole upload.

Effect: at 1 Mbit/s up to about 30 s of delay for clock, object changes, chest locks and chat for the players
already in; without UDP the host also stands still on their screens. blob.rs says chunks "let other messages in
between", which holds only to this extent.

Minimal fix: give blob chunks their own small queue (or `channel(8)`), and have the writer prefer other frames.

Test idea: throttled proxy, 2 MB blob, then one game message: it must arrive before the blob finishes.

Confidence: high on the mechanism, medium on how often it is noticeable.

## Checked and found sound

- Frame decoding (`proto.rs`): length bounds, 4 KB first frame, short relay/UDP packets; no panic path found on
  malformed input (also `blob::Assembler::push` / `unpack`: size, order and inflate limits; blobs only accepted
  from the host; the name check on `blob_out_` files).
- Hub queue limits: byte limit above the largest transfer; realistic snapshots stay far below 8192 frames; a
  dropped or stalled peer is kicked, its UDP token removed and `PeerLeft` / host-left sent by its `serve` task.
- Eight players, large snapshot, direct hosting: one `Arc` per frame, per-peer FIFO, stats/poses do not disturb it.
- Ordering: `Welcome` is written before the queued frames; one writer per connection on both sides; incoming
  frames are read by their own task (no partial-read loss).
- Reconnect into a full session (seat wait), and the same game reconnecting before the hub dropped its old peer
  (the mod's `run` id keeps it from being refused as a duplicate).
- Relay host change: passwords and farm info cleared with the host; "already has a host" is retried; peer ids are
  not reused quickly.
- UDP: token checked both ways, address follows the latest valid datagram, TCP fallback until the player says it
  hears us; oversize poses go over TCP.
- Client task cleanup on normal session end (beacon, writer, reader, blob sender, unpacker). Only aborting
  `client::run` itself (`Companion::stop`, process exit) leaves them detached; no player effect.
