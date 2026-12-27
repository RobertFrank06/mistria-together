//! File transfers between games (world snapshots are megabytes of JSON, far
//! too big for the message path).
//!
//! The sending game writes `blob_out_*` into its ipc directory and asks its
//! companion to ship it. The data is deflated, cut into chunks that interleave
//! with normal traffic, reassembled on the other side and written to that
//! game's ipc directory as `blob_in_<n>.dat`. File names never cross the
//! network: the receiver picks its own.

use crate::proto::{Frame, RelayKind, TO_ALL, TO_HOST};
use anyhow::{anyhow, bail, Result};
use flate2::read::{DeflateDecoder, DeflateEncoder};
use flate2::Compression;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::io::Read;
use std::path::{Path, PathBuf};
use tokio::sync::mpsc::Sender;

/// Small enough that a slow line shows progress and lets other messages in between.
const CHUNK: usize = 16 * 1024;
pub(crate) const MAX_COMPRESSED: usize = 64 * 1024 * 1024;
const MAX_RAW: u64 = 64 * 1024 * 1024;
const MAX_CHUNKS: u32 = (MAX_COMPRESSED / CHUNK) as u32 + 2;
/// Open transfers kept per sending peer. The companion sends one at a time,
/// but a world snapshot is two files back to back (terrain, then world), and
/// an older companion may interleave them.
const MAX_OPEN_PER_PEER: usize = 3;

#[derive(Serialize, Deserialize)]
struct Header {
    kind: String,
    #[serde(default)]
    meta: serde_json::Value,
    raw_len: u64,
}

fn valid_kind(kind: &str) -> bool {
    !kind.is_empty()
        && kind.len() <= 24
        && kind
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_')
}

/// Handle `{t:"blob", to, kind, file, meta}` from the game.
pub async fn send(
    dir: &Path,
    req: &serde_json::Value,
    blob_id: u32,
    tx: Sender<Vec<u8>>,
) -> Result<()> {
    let file = req
        .get("file")
        .and_then(|v| v.as_str())
        .ok_or_else(|| anyhow!("blob request without a file"))?;
    // The game only ever names files it just wrote next to its batches.
    if !file.starts_with("blob_out_") || file.contains(['/', '\\']) || file.contains("..") {
        bail!("refusing to send {file:?}");
    }
    let kind = req
        .get("kind")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();
    if !valid_kind(&kind) {
        bail!("bad blob kind {kind:?}");
    }
    let to = match req.get("to").and_then(|v| v.as_i64()).unwrap_or(-1) {
        -1 => TO_ALL,
        -2 => TO_HOST,
        id @ 1..=253 => id as u8,
        other => bail!("bad blob destination {other}"),
    };
    let meta = req.get("meta").cloned().unwrap_or(serde_json::Value::Null);
    let path = dir.join(file);

    let log_kind = kind.clone();
    let (packed, raw_len) = tokio::task::spawn_blocking(move || -> Result<(Vec<u8>, usize)> {
        let raw =
            std::fs::read(&path).map_err(|e| anyhow!("cannot read {}: {e}", path.display()))?;
        let _ = std::fs::remove_file(&path);
        // The receiver refuses anything larger: say so here instead of
        // sending megabytes it will throw away.
        if raw.len() as u64 > MAX_RAW {
            bail!(
                "{} is too large to send ({} MB, the limit is {} MB)",
                kind,
                raw.len() / 1_048_576,
                MAX_RAW / 1_048_576
            );
        }
        let header = serde_json::to_vec(&Header {
            kind,
            meta,
            raw_len: raw.len() as u64,
        })?;
        let mut out = Vec::with_capacity(raw.len() / 6 + header.len() + 16);
        out.extend_from_slice(&(header.len() as u32).to_be_bytes());
        out.extend_from_slice(&header);
        DeflateEncoder::new(&raw[..], Compression::fast()).read_to_end(&mut out)?;
        Ok((out, raw.len()))
    })
    .await??;
    if packed.len() > MAX_COMPRESSED {
        bail!("file too large to send ({} MB)", packed.len() / 1_048_576);
    }
    crate::log!(
        "sending {log_kind} ({} KB, {} KB packed)",
        raw_len / 1024,
        packed.len() / 1024
    );

    let total = packed.len().div_ceil(CHUNK).max(1) as u32;
    for (idx, chunk) in packed.chunks(CHUNK).enumerate() {
        let mut payload = Vec::with_capacity(12 + chunk.len());
        payload.extend_from_slice(&blob_id.to_be_bytes());
        payload.extend_from_slice(&(idx as u32).to_be_bytes());
        payload.extend_from_slice(&total.to_be_bytes());
        payload.extend_from_slice(chunk);
        let frame = Frame::Relay {
            peer: to,
            kind: RelayKind::Blob,
            payload,
        }
        .encode();
        tx.send(frame)
            .await
            .map_err(|_| anyhow!("connection closed"))?;
    }
    Ok(())
}

pub struct Finished {
    pub from: u8,
    pub kind: String,
    pub file: String,
    pub meta: serde_json::Value,
}

/// A transfer whose chunks have all arrived, still packed. Unpacking and
/// writing it is slow (up to 64 MB): do it off the network loop with
/// [`unpack`].
pub struct Complete {
    from: u8,
    data: Vec<u8>,
}

struct Partial {
    total: u32,
    next: u32,
    /// Arrival order, to drop the oldest when too many are open.
    started: u64,
    data: Vec<u8>,
}

/// Collects chunks. Holds packed data only; never touches the disk.
pub struct Assembler {
    partial: HashMap<(u8, u32), Partial>,
    started: u64,
}

impl Default for Assembler {
    fn default() -> Self {
        Self::new()
    }
}

impl Assembler {
    pub fn new() -> Self {
        Assembler {
            partial: HashMap::new(),
            started: 0,
        }
    }

    /// Feed one chunk. The chunks of one transfer arrive in order (they travel
    /// on TCP); several transfers from one peer may interleave.
    pub fn push(&mut self, from: u8, payload: &[u8]) -> Result<Option<Complete>> {
        if payload.len() < 12 {
            bail!("short chunk");
        }
        let id = u32::from_be_bytes(payload[0..4].try_into().unwrap());
        let idx = u32::from_be_bytes(payload[4..8].try_into().unwrap());
        let total = u32::from_be_bytes(payload[8..12].try_into().unwrap());
        let chunk = &payload[12..];
        if total == 0 || total > MAX_CHUNKS {
            bail!("bad chunk count {total}");
        }
        let key = (from, id);
        if idx == 0 {
            // A restarted id replaces its old transfer; beyond the limit the
            // oldest open transfer from this peer is dropped.
            self.partial.remove(&key);
            while self.partial.keys().filter(|(f, _)| *f == from).count() >= MAX_OPEN_PER_PEER {
                let oldest = self
                    .partial
                    .iter()
                    .filter(|((f, _), _)| *f == from)
                    .min_by_key(|(_, p)| p.started)
                    .map(|(k, _)| *k)
                    .unwrap();
                self.partial.remove(&oldest);
            }
            self.started += 1;
            self.partial.insert(
                key,
                Partial {
                    total,
                    next: 0,
                    started: self.started,
                    data: Vec::new(),
                },
            );
        }
        // The byte cap covers everything this peer has open, not one transfer.
        let open_bytes: usize = self
            .partial
            .iter()
            .filter(|((f, _), _)| *f == from)
            .map(|(_, p)| p.data.len())
            .sum();
        let part = self
            .partial
            .get_mut(&key)
            .ok_or_else(|| anyhow!("chunk for an unknown transfer"))?;
        if idx != part.next || total != part.total || open_bytes + chunk.len() > MAX_COMPRESSED {
            self.partial.remove(&key);
            bail!("transfer out of sequence");
        }
        part.data.extend_from_slice(chunk);
        part.next += 1;
        if part.next < part.total {
            return Ok(None);
        }
        let part = self.partial.remove(&key).unwrap();
        Ok(Some(Complete {
            from,
            data: part.data,
        }))
    }

    pub fn forget(&mut self, from: u8) {
        self.partial.retain(|(f, _), _| *f != from);
    }
}

/// Unpack a finished transfer and write it to `dir` as `blob_in_<from>_<n>.dat`.
/// Blocking: run it with `spawn_blocking`. Returns what to tell the game and
/// the written path (for cleanup).
pub fn unpack(dir: &Path, n: u32, done: Complete) -> Result<(Finished, PathBuf)> {
    let data = done.data;
    if data.len() < 4 {
        bail!("empty transfer");
    }
    let header_len = u32::from_be_bytes(data[0..4].try_into().unwrap()) as usize;
    if header_len > 1_048_576 || data.len() < 4 + header_len {
        bail!("bad transfer header");
    }
    let header: Header = serde_json::from_slice(&data[4..4 + header_len])?;
    if !valid_kind(&header.kind) || header.raw_len > MAX_RAW {
        bail!("bad transfer header");
    }
    let mut raw = Vec::with_capacity((header.raw_len as usize).min(1024 * 1024));
    DeflateDecoder::new(&data[4 + header_len..])
        .take(header.raw_len + 1)
        .read_to_end(&mut raw)?;
    if raw.len() as u64 != header.raw_len {
        bail!("transfer has the wrong length");
    }
    let file = format!("blob_in_{}_{}.dat", done.from, n);
    let tmp = dir.join(format!("blob_{n}.tmp"));
    std::fs::write(&tmp, &raw)?;
    let dest = dir.join(&file);
    std::fs::rename(&tmp, &dest)?;
    Ok((
        Finished {
            from: done.from,
            kind: header.kind,
            file,
            meta: header.meta,
        },
        dest,
    ))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::proto::Frame;

    /// Random-ish bytes that do not compress away, so a file needs many chunks.
    fn noise(seed: u32, len: usize) -> Vec<u8> {
        let mut x = seed.wrapping_mul(2_654_435_761).max(1);
        (0..len)
            .map(|_| {
                x ^= x << 13;
                x ^= x >> 17;
                x ^= x << 5;
                x as u8
            })
            .collect()
    }

    /// N3: two transfers to one peer at the same time must both arrive.
    #[tokio::test(flavor = "multi_thread", worker_threads = 2)]
    async fn concurrent_sends_to_one_peer_both_arrive() {
        let out = tempfile::tempdir().unwrap();
        let inbox = tempfile::tempdir().unwrap();
        let terrain = noise(1, 5 * CHUNK + 123);
        let world = noise(2, 7 * CHUNK + 45);
        std::fs::write(out.path().join("blob_out_1_terrain.bin"), &terrain).unwrap();
        std::fs::write(out.path().join("blob_out_1_world.json"), &world).unwrap();

        // A small queue, so both senders wait on it and their chunks interleave.
        let (tx, mut rx) = tokio::sync::mpsc::channel::<Vec<u8>>(1);
        let dir = out.path().to_path_buf();
        let reqs = [
            serde_json::json!({"t": "blob", "to": 2, "kind": "terrain", "file": "blob_out_1_terrain.bin"}),
            serde_json::json!({"t": "blob", "to": 2, "kind": "world", "file": "blob_out_1_world.json"}),
        ];
        let mut tasks = Vec::new();
        for (i, req) in reqs.into_iter().enumerate() {
            let (dir, tx) = (dir.clone(), tx.clone());
            tasks.push(tokio::spawn(async move {
                send(&dir, &req, i as u32 + 1, tx).await.unwrap();
            }));
        }
        drop(tx);

        // A busy connection: both senders have packed their file and wait on
        // the queue before anything drains.
        tokio::time::sleep(std::time::Duration::from_millis(300)).await;
        let mut asm = Assembler::new();
        let mut got = HashMap::new();
        let mut n = 0;
        while let Some(frame) = rx.recv().await {
            let Frame::Relay { payload, .. } = Frame::decode(&frame[4..]).unwrap() else {
                panic!("not a relay frame");
            };
            if let Some(done) = asm.push(1, &payload).unwrap() {
                n += 1;
                let (done, path) = unpack(inbox.path(), n, done).unwrap();
                got.insert(done.kind, std::fs::read(path).unwrap());
            }
        }
        for t in tasks {
            t.await.unwrap();
        }
        assert_eq!(got.get("terrain"), Some(&terrain), "terrain arrived intact");
        assert_eq!(got.get("world"), Some(&world), "world arrived intact");
    }
}
