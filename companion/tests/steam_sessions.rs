//! The background companion with a stand-in for Steam's library. Two companions
//! find, invite and join each other through it, as on two computers with two
//! accounts; the helper survives being stopped; and Steam is let go when the game
//! ended (Steam counts it as running for as long as the program that opened it lives).
#![cfg(target_os = "linux")]

use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

/// Steam between the test's companions: a folder (`FAKE_STEAM`) in which every
/// account (`FAKE_STEAM_ID`) leaves its presence, messages and invitations. As with
/// the real one, a stranger's messages wait until the session is accepted, and
/// nothing opens while Steam is not running (the file `running`).
const LIBRARY: &str = r#"
#define _GNU_SOURCE
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <unistd.h>
typedef uint64_t u64;
typedef struct { void *data; int size; uint32_t conn; u64 from; char rest[128]; } Msg;
typedef struct { int user; int id; void *data; int size; } Callback;
static int thing;
static u64 me, known[16], asked[16];
static int n_known, n_asked, seq;
static char *root(void) { return getenv("FAKE_STEAM"); }
static void path(char *out, u64 who, const char *what) {
    snprintf(out, 512, "%s/%llu.%s", root(), (unsigned long long)who, what);
}
static bool exists(u64 who, const char *what) { char p[512]; path(p, who, what); return access(p, F_OK) == 0; }
static int slurp(const char *p, char *out, int max) {
    FILE *f = fopen(p, "rb"); if (!f) return -1;
    int n = fread(out, 1, max, f); fclose(f); return n;
}
static void put(const char *p, const void *data, int size) {
    char tmp[600]; snprintf(tmp, 600, "%s/tmp.%d", root(), getpid());
    FILE *f = fopen(tmp, "wb"); fwrite(data, 1, size, f); fclose(f); rename(tmp, p);
}
static bool in(u64 *l, int n, u64 x) { for (int i = 0; i < n; i++) if (l[i] == x) return true; return false; }
static void know(u64 x) { if (!in(known, n_known, x) && n_known < 16) known[n_known++] = x; }
static bool running(void) { char p[512]; snprintf(p, 512, "%s/running", root()); return access(p, F_OK) == 0; }

int SteamAPI_InitFlat(char *e) {
    if (!running()) { strcpy(e, "no Steam"); return 1; }
    me = strtoull(getenv("FAKE_STEAM_ID"), 0, 10);
    char p[512]; path(p, me, "on"); put(p, "1", 1); return 0;
}
void SteamAPI_Shutdown(void) {
    char p[512]; const char *all[] = {"on", "mt_farm", "mt_locked", "connect"};
    for (int i = 0; i < 4; i++) { path(p, me, all[i]); unlink(p); }
}
int32_t SteamAPI_GetHSteamPipe(void) { return 1; }
void SteamAPI_ManualDispatch_Init(void) {}
void SteamAPI_ManualDispatch_RunFrame(int32_t p) {}
void SteamAPI_ManualDispatch_FreeLastCallback(int32_t p) {}
void *SteamAPI_SteamNetworkingMessages_SteamAPI_v002(void) { return &thing; }
void *SteamAPI_SteamFriends_v018(void) { return &thing; }
void *SteamAPI_SteamUser_v023(void) { return &thing; }
void *SteamAPI_SteamNetworkingUtils_SteamAPI_v004(void) { return &thing; }
void SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess(void *s) {}
uint64_t SteamAPI_ISteamUser_GetSteamID(void *s) { return me; }
void SteamAPI_SteamNetworkingIdentity_SetSteamID64(u64 *i, u64 v) { *i = v; }
uint64_t SteamAPI_SteamNetworkingIdentity_GetSteamID64(const u64 *i) { return *i; }

int SteamAPI_ISteamNetworkingMessages_SendMessageToUser(void *s, const u64 *to, const void *data, uint32_t size, int flags, int channel) {
    know(*to);
    char what[64], p[512];
    snprintf(what, 64, "msg.%d.%llu.%09d", channel, (unsigned long long)me, seq++);
    path(p, *to, what); put(p, data, size); return 1;
}
static int mine(const struct dirent *d) {
    char start[64]; snprintf(start, 64, "%llu.msg.", (unsigned long long)me);
    return strncmp(d->d_name, start, strlen(start)) == 0;
}
int SteamAPI_ISteamNetworkingMessages_ReceiveMessagesOnChannel(void *s, int channel, Msg **out, int max) {
    struct dirent **l; int n = scandir(root(), &l, mine, versionsort), got = 0;
    for (int i = 0; i < n; i++) {
        int ch; unsigned long long a, from; int q;
        if (got < max && sscanf(l[i]->d_name, "%llu.msg.%d.%llu.%d", &a, &ch, &from, &q) == 4 && ch == channel && in(known, n_known, from)) {
            char p[512]; snprintf(p, 512, "%s/%s", root(), l[i]->d_name);
            Msg *m = calloc(1, sizeof *m); m->data = malloc(1 << 20);
            m->size = slurp(p, m->data, 1 << 20); m->from = from; unlink(p); out[got++] = m;
        }
        free(l[i]);
    }
    if (n >= 0) free(l);
    return got;
}
void SteamAPI_SteamNetworkingMessage_t_Release(Msg *m) { free(m->data); free(m); }
bool SteamAPI_ISteamNetworkingMessages_AcceptSessionWithUser(void *s, const u64 *i) { know(*i); return true; }
bool SteamAPI_ISteamNetworkingMessages_CloseSessionWithUser(void *s, const u64 *i) { return true; }

bool SteamAPI_ManualDispatch_GetNextCallback(int32_t p, Callback *m) {
    static char data[1024]; static bool told;
    memset(data, 0, sizeof data); m->data = data; m->size = sizeof data;
    if (!running()) { if (told) return false; told = true; m->id = 704; return true; }
    told = false;
    struct dirent **l; int n = scandir(root(), &l, mine, versionsort); u64 who = 0;
    for (int i = 0; i < n; i++) {
        int ch; unsigned long long a, from; int q;
        if (!who && sscanf(l[i]->d_name, "%llu.msg.%d.%llu.%d", &a, &ch, &from, &q) == 4
            && !in(known, n_known, from) && !in(asked, n_asked, from)) who = from;
        free(l[i]);
    }
    if (n >= 0) free(l);
    if (who) { asked[n_asked++] = who; memcpy(data, &who, 8); m->id = 1251; return true; }
    char f[512]; path(f, me, "invited");
    if (slurp(f, data + 8, 256) > 0) { unlink(f); m->id = 337; return true; }
    return false;
}

bool SteamAPI_ISteamFriends_SetRichPresence(void *s, const char *k, const char *v) {
    char p[512]; path(p, me, k);
    if (*v) put(p, v, strlen(v)); else unlink(p);
    return true;
}
const char *SteamAPI_ISteamFriends_GetFriendRichPresence(void *s, u64 f, const char *k) {
    static char out[256]; char p[512]; path(p, f, k); memset(out, 0, 256);
    /* Between two real accounts it did not arrive (2026-12-29). */
    char no[512]; snprintf(no, 512, "%s/no_presence", root());
    if (access(no, F_OK) != 0) slurp(p, out, 255);
    return out;
}
/* The other account of the test: numbers ending in 1 and 2. */
static u64 friend(void) { return me % 10 == 1 ? me + 1 : me - 1; }
int SteamAPI_ISteamFriends_GetFriendCount(void *s, int f) { return 1; }
uint64_t SteamAPI_ISteamFriends_GetFriendByIndex(void *s, int i, int f) { return friend(); }
const char *SteamAPI_ISteamFriends_GetFriendPersonaName(void *s, u64 f) { return "Friend"; }
int SteamAPI_ISteamFriends_GetFriendPersonaState(void *s, u64 f) { return exists(f, "on"); }
bool SteamAPI_ISteamFriends_HasFriend(void *s, u64 f, int x) { return f == friend(); }
bool SteamAPI_ISteamFriends_GetFriendGamePlayed(void *s, u64 f, u64 *g) { g[0] = 2142790; return exists(f, "on"); }
bool SteamAPI_ISteamFriends_InviteUserToGame(void *s, u64 f, const char *c) {
    char p[512]; path(p, f, "invited"); put(p, c, strlen(c)); return true;
}
"#;

struct Stop(Child);

impl Drop for Stop {
    fn drop(&mut self) {
        // The first one first: it would start another worker.
        let workers = workers(self.0.id());
        let _ = self.0.kill();
        let _ = self.0.wait();
        for worker in workers {
            let _ = Command::new("kill").arg(worker.to_string()).status();
        }
    }
}

fn workers(parent: u32) -> Vec<u32> {
    std::fs::read_dir("/proc")
        .unwrap()
        .flatten()
        .filter_map(|e| {
            let pid = e.file_name().to_str()?.parse().ok()?;
            let stat = std::fs::read_to_string(e.path().join("stat")).ok()?;
            let of: u32 = stat.rsplit_once(')')?.1.split(' ').nth(2)?.parse().ok()?;
            (of == parent).then_some(pid)
        })
        .collect()
}

fn wait_for(what: &str, secs: u64, mut done: impl FnMut() -> bool) {
    let start = Instant::now();
    while !done() {
        assert!(start.elapsed() < Duration::from_secs(secs), "no {what}");
        std::thread::sleep(Duration::from_millis(100));
    }
}

/// One computer: a home, its companion, its game's heartbeat and its Steam account.
struct Computer {
    companion: Stop,
    home: PathBuf,
    ipc: PathBuf,
    port: u16,
    seq: u32,
    game: Arc<Mutex<Option<serde_json::Value>>>,
    process: Mutex<Option<Stop>>,
}

/// Steam's folder and library, for all computers of a test.
struct FakeSteam(tempfile::TempDir);

impl FakeSteam {
    fn new() -> FakeSteam {
        let dir = tempfile::tempdir().unwrap();
        let source = dir.path().join("steam.c");
        std::fs::write(&source, LIBRARY).unwrap();
        let built = Command::new("cc")
            .args(["-shared", "-fPIC", "-w", "-o"])
            .args([&dir.path().join("libsteam_api.so"), &source])
            .status();
        assert!(built.is_ok_and(|s| s.success()), "a C compiler is needed");
        std::fs::create_dir(dir.path().join("steam")).unwrap();
        let steam = FakeSteam(dir);
        steam.run(true);
        steam
    }

    fn run(&self, on: bool) {
        let running = self.0.path().join("steam/running");
        if on {
            std::fs::write(running, "").unwrap();
        } else {
            std::fs::remove_file(running).unwrap();
        }
    }

    /// Account 1 or 2 with its companion, no game yet.
    fn computer(&self, account: u16) -> Computer {
        let home = self.0.path().join(format!("home{account}"));
        let ipc = home.join(".local/share/FieldsOfMistria/mod_data/mistria_together/ipc");
        std::fs::create_dir_all(&ipc).unwrap();
        // Ports of this test process and account only.
        let port = 28_000 + (std::process::id() % 8_000) as u16 * 4 + account + self.salt();
        let companion = Stop(
            Command::new(env!("CARGO_BIN_EXE_mistria-together"))
                .arg("daemon")
                .env("HOME", &home)
                .env_remove("XDG_DATA_HOME")
                .env_remove("XDG_CONFIG_HOME")
                .env_remove("MISTRIA_TOGETHER_STEAM")
                .env(
                    "MISTRIA_TOGETHER_STEAM_LIB",
                    self.0.path().join("libsteam_api.so"),
                )
                .env("MISTRIA_TOGETHER_GAME_PROCESS", format!("mt{port}"))
                .env("MISTRIA_TOGETHER_BEACON_PORT", "27999")
                .env("FAKE_STEAM", self.0.path().join("steam"))
                .env(
                    "FAKE_STEAM_ID",
                    (76_561_197_960_287_930 + u64::from(account)).to_string(),
                )
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .spawn()
                .unwrap(),
        );
        let game = Arc::new(Mutex::new(None::<serde_json::Value>));
        let (beating, dir) = (Arc::downgrade(&game), ipc.clone());
        std::thread::spawn(move || {
            let mut hb = 0;
            while let Some(game) = beating.upgrade() {
                hb += 1;
                if let Some(mut file) = game.lock().unwrap().clone() {
                    file["hb"] = hb.into();
                    put(&dir, "game", &file);
                }
                drop(game);
                std::thread::sleep(Duration::from_millis(200));
            }
        });
        Computer {
            companion,
            home,
            ipc,
            port,
            seq: 0,
            game,
            process: Mutex::new(None),
        }
    }

    /// Tests of this file run at the same time: keep their ports apart.
    fn salt(&self) -> u16 {
        static NEXT: std::sync::atomic::AtomicU16 = std::sync::atomic::AtomicU16::new(0);
        static MINE: Mutex<Vec<(PathBuf, u16)>> = Mutex::new(Vec::new());
        let mut mine = MINE.lock().unwrap();
        let path = self.0.path().to_path_buf();
        if let Some((_, salt)) = mine.iter().find(|(p, _)| *p == path) {
            return *salt;
        }
        let salt = NEXT.fetch_add(1, std::sync::atomic::Ordering::Relaxed) * 400;
        mine.push((path, salt));
        salt
    }
}

fn put(dir: &Path, name: &str, value: &serde_json::Value) {
    let tmp = dir.join(format!("{name}.tmp"));
    std::fs::write(&tmp, value.to_string()).unwrap();
    std::fs::rename(tmp, dir.join(format!("{name}.json"))).unwrap();
}

impl Computer {
    /// The game at its title, or with a farm loaded.
    fn play(&self, farm: Option<&str>) {
        self.process.lock().unwrap().get_or_insert_with(|| {
            let program = self.home.join(format!("mt{}", self.port));
            // Its own small program: some systems' `sleep` goes by its name. The
            // compiler writes it, so no other test holds it open for writing.
            if !program.exists() {
                let source = program.with_extension("c");
                std::fs::write(
                    &source,
                    "#include <unistd.h>\nint main(void) { sleep(600); return 0; }\n",
                )
                .unwrap();
                let built = Command::new("cc")
                    .arg("-o")
                    .args([&program, &source])
                    .status();
                assert!(built.unwrap().success(), "no C compiler");
            }
            Stop(Command::new(&program).spawn().unwrap())
        });
        *self.game.lock().unwrap() = Some(serde_json::json!({
            "proto": 31, "ver": "1.0.0", "sid": self.port.to_string(),
            "ready": farm.is_some(), "name": "Ari", "farm": farm.unwrap_or(""),
            "farm_id": farm.unwrap_or(""),
        }));
    }

    fn quit(&self) {
        *self.game.lock().unwrap() = None;
        *self.process.lock().unwrap() = None;
    }

    fn choose(&mut self, mode: &str, addr: &str, access: &str) {
        self.seq += 1;
        put(
            &self.ipc,
            "control",
            &serde_json::json!({
                "seq": self.seq, "nonce": self.seq, "mode": mode, "addr": addr,
                "port": self.port, "access": access,
            }),
        );
    }

    fn link(&self) -> serde_json::Value {
        std::fs::read_to_string(self.ipc.join("link.json"))
            .ok()
            .and_then(|t| serde_json::from_str(&t).ok())
            .unwrap_or_default()
    }

    fn log(&self) -> String {
        std::fs::read_to_string(
            self.home
                .join(".local/share/mistria-together/companion.log"),
        )
        .unwrap_or_default()
    }

    fn worker(&self) -> Option<u32> {
        workers(self.companion.0.id()).first().copied()
    }

    fn wait(&self, what: &str, secs: u64, done: impl Fn(&serde_json::Value) -> bool) {
        let start = Instant::now();
        while !done(&self.link()) {
            assert!(
                start.elapsed() < Duration::from_secs(secs),
                "no {what}\n{:#}\n{}",
                self.link(),
                self.log()
            );
            std::thread::sleep(Duration::from_millis(100));
        }
    }
}

fn friend(link: &serde_json::Value) -> &serde_json::Value {
    &link["steam"]["friends"][0]
}

const HOST: &str = "steam:76561197960287931";
const GUEST: &str = "steam:76561197960287932";

#[test]
fn a_friend_finds_the_farm_and_joins_through_steam() {
    let steam = FakeSteam::new();
    let (mut host, mut guest) = (steam.computer(1), steam.computer(2));
    host.play(None);
    guest.play(None);
    guest.wait("friend in the game", 20, |l| friend(l)["playing"] == true);
    assert!(friend(&guest.link())["farm"].is_null(), "nobody hosts yet");

    // Everybody, also who is not in the game, is in a file of its own.
    wait_for("the friends list", 10, || {
        std::fs::read_to_string(guest.ipc.join("friends.json")).is_ok_and(|t| t.contains(HOST))
    });
    host.choose("host", "", "friends");
    host.play(Some("Sunny"));
    guest.wait("open farm", 10, |l| friend(l)["farm"] == "Sunny");
    assert_eq!(friend(&guest.link())["addr"], HOST);

    guest.choose("join", HOST, "");
    guest.play(Some("Sunny"));
    guest.wait("connection", 15, |l| l["state"] == "connected");
    host.wait("second player", 5, |l| {
        l["detail"].as_str().is_some_and(|d| d.contains("2 player"))
    });

    // The one who hosted goes on to join the other: the way that failed.
    guest.choose("off", "", "");
    guest.play(None);
    host.choose("off", "", "");
    host.play(None);
    host.wait("end of hosting", 10, |l| l["mode"] == "off");
    guest.choose("host", "", "friends");
    guest.play(Some("Oak"));
    host.wait("the other farm", 10, |l| friend(l)["farm"] == "Oak");
    host.choose("join", GUEST, "");
    host.play(Some("Oak"));
    host.wait("connection the other way", 15, |l| {
        l["state"] == "connected"
    });
}

#[test]
fn a_friend_finds_the_farm_when_steam_passes_no_presence_on() {
    let steam = FakeSteam::new();
    std::fs::write(steam.0.path().join("steam/no_presence"), "").unwrap();
    let (mut host, guest) = (steam.computer(1), steam.computer(2));
    guest.play(None);
    host.play(Some("Sunny"));
    host.choose("host", "", "friends");
    guest.wait("open farm", 25, |l| friend(l)["farm"] == "Sunny");
    assert_eq!(friend(&guest.link())["addr"], HOST);

    // For invited friends only: gone, until this one is invited.
    host.choose("host", "", "invite");
    guest.wait("a farm that is hidden", 20, |l| friend(l)["farm"].is_null());
    std::thread::sleep(Duration::from_secs(4));
    assert!(friend(&guest.link())["farm"].is_null(), "it stays hidden");
    host.choose("invite", GUEST, "");
    guest.wait("the farm it was invited to", 10, |l| {
        friend(l)["farm"] == "Sunny"
    });

    host.choose("off", "", "");
    guest.wait("a closed farm", 20, |l| friend(l)["farm"].is_null());
}

#[test]
fn a_farm_for_invited_friends_is_hidden_and_closed_to_others() {
    let steam = FakeSteam::new();
    let (mut host, mut guest) = (steam.computer(1), steam.computer(2));
    host.play(Some("Sunny"));
    guest.play(None);
    host.choose("host", "", "invite");
    host.wait("hosting", 15, |l| {
        l["state"] == "hosting" && l["steam"]["on"] == true
    });
    guest.wait("Steam", 15, |l| friend(l)["playing"] == true);
    std::thread::sleep(Duration::from_secs(2));
    assert!(friend(&guest.link())["farm"].is_null(), "it is not shown");

    host.choose("invite", GUEST, "");
    guest.wait("invitation", 10, |l| l["steam"]["join"] == HOST);
    guest.choose("join", HOST, "");
    guest.play(Some("Sunny"));
    guest.wait("connection", 15, |l| l["state"] == "connected");
}

#[test]
fn nobody_gets_into_an_invited_farm_uninvited() {
    let steam = FakeSteam::new();
    let (mut host, mut guest) = (steam.computer(1), steam.computer(2));
    host.play(Some("Sunny"));
    host.choose("host", "", "invite");
    host.wait("hosting", 15, |l| {
        l["state"] == "hosting" && l["steam"]["on"] == true
    });
    guest.play(Some("Sunny"));
    guest.wait("Steam", 15, |l| l["steam"]["on"] == true);
    guest.choose("join", HOST, "");
    wait_for("refusal", 15, || host.log().contains("turned away"));
    assert_ne!(guest.link()["state"], "connected");
}

#[test]
fn who_joined_before_needs_an_invitation_too() {
    let steam = FakeSteam::new();
    let (mut host, mut guest) = (steam.computer(1), steam.computer(2));
    host.play(Some("Sunny"));
    host.choose("host", "", "friends");
    guest.play(Some("Sunny"));
    guest.wait("Steam", 15, |l| l["steam"]["on"] == true);
    guest.choose("join", HOST, "");
    guest.wait("connection", 15, |l| l["state"] == "connected");

    // Who is here stays when the farm is closed to others.
    host.choose("access", "", "invite");
    std::thread::sleep(Duration::from_secs(3));
    assert_eq!(guest.link()["state"], "connected");

    // The farm is opened again another time, for invited friends.
    guest.choose("off", "", "");
    guest.wait("the end", 10, |l| l["mode"] == "off");
    host.choose("off", "", "");
    wait_for("end of the farm in Steam", 10, || {
        host.log().contains("the farm is no longer shown")
    });
    host.choose("host", "", "invite");
    host.wait("hosting", 15, |l| l["state"] == "hosting");
    std::thread::sleep(Duration::from_secs(1));
    guest.choose("join", HOST, "");
    wait_for("refusal", 15, || host.log().contains("turned away"));
    std::thread::sleep(Duration::from_secs(2));
    assert_ne!(guest.link()["state"], "connected");
}

#[test]
fn a_helper_that_starts_anew_goes_on_hosting_after_an_invitation() {
    let steam = FakeSteam::new();
    let mut host = steam.computer(1);
    host.play(Some("Sunny"));
    host.choose("host", "", "friends");
    host.wait("hosting", 15, |l| {
        l["state"] == "hosting" && l["steam"]["on"] == true
    });
    let session = serde_json::json!({
        "seq": 1, "nonce": 1, "mode": "host", "port": host.port, "access": "friends",
    });
    put(
        &host.ipc,
        "control",
        &serde_json::json!({
            "seq": 9, "nonce": 9, "mode": "invite", "addr": GUEST, "session": session,
        }),
    );
    let invited = steam.0.path().join("steam/76561197960287932.invited");
    wait_for("invitation", 10, || invited.exists());
    std::fs::remove_file(&invited).unwrap();

    let old = host.worker().unwrap();
    let _ = Command::new("kill").arg(old.to_string()).status();
    wait_for("new worker", 10, || host.worker().is_some_and(|w| w != old));
    host.wait("hosting again", 20, |l| {
        l["state"] == "hosting" && l["steam"]["on"] == true
    });
    std::thread::sleep(Duration::from_secs(1));
    assert!(!invited.exists(), "the invitation is not sent twice");
}

#[test]
fn the_helper_comes_back_after_steam_stopped_it() {
    let steam = FakeSteam::new();
    let mut pc = steam.computer(1);
    pc.play(Some("Sunny"));
    pc.choose("host", "", "friends");
    pc.wait("hosting", 20, |l| {
        l["state"] == "hosting" && l["steam"]["on"] == true
    });
    // With SIGTERM it ends in good order, with SIGKILL as in a crash.
    for signal in ["-TERM", "-KILL"] {
        let first = pc.worker().unwrap();
        let _ = Command::new("kill")
            .args([signal, &first.to_string()])
            .status();
        wait_for("new worker", 20, || pc.worker().is_some_and(|w| w != first));
        pc.wait("hosting again", 20, |l| {
            l["state"] == "hosting" && l["steam"]["on"] == true
        });
    }
}

#[test]
fn the_helper_works_only_while_the_game_runs() {
    let steam = FakeSteam::new();
    let mut pc = steam.computer(1);
    std::fs::write(
        pc.home.join(".local/share/FieldsOfMistria/log.txt"),
        "the game's log",
    )
    .unwrap();
    // An earlier game left this behind.
    pc.choose("host", "", "friends");
    std::thread::sleep(Duration::from_secs(3));
    assert_eq!(pc.worker(), None, "nothing runs before the game does");
    pc.play(None);
    pc.wait("Steam", 20, |l| l["steam"]["on"] == true);
    // Longer at the title than the companion waits for a sign of life.
    std::thread::sleep(Duration::from_secs(18));
    assert!(!pc.log().contains("steam: closed"), "{}", pc.log());
    pc.quit();
    // At once: Steam does not start the game again before.
    let start = Instant::now();
    while pc.worker().is_some() {
        assert!(start.elapsed() < Duration::from_secs(5), "{}", pc.log());
        std::thread::sleep(Duration::from_millis(100));
    }
    std::thread::sleep(Duration::from_secs(3));
    assert_eq!(pc.worker(), None, "and nothing after it");
    // Its logs are kept before the next game starts them anew.
    let logs = pc.home.join(".local/share/mistria-together/logs");
    wait_for("the kept logs", 5, || {
        std::fs::read_dir(&logs).is_ok_and(|d| d.count() > 0)
    });
    pc.play(None);
    wait_for("second Steam", 20, || {
        pc.log().matches("steam: open").count() == 2
    });
}

#[test]
fn steam_may_start_late_and_restart() {
    let steam = FakeSteam::new();
    steam.run(false);
    let pc = steam.computer(1);
    pc.play(None);
    pc.wait("helper", 10, |l| l["steam"]["on"] == false);
    wait_for("a first try", 10, || {
        pc.log().contains("Steam did not answer")
    });
    steam.run(true);
    pc.wait("Steam", 25, |l| l["steam"]["on"] == true);
    steam.run(false);
    pc.wait("notice that it closed", 10, |l| l["steam"]["on"] == false);
    steam.run(true);
    pc.wait("Steam again", 25, |l| l["steam"]["on"] == true);
}

#[test]
fn a_game_by_another_name_is_found_by_its_sign_of_life() {
    let steam = FakeSteam::new();
    let pc = steam.computer(1);
    // It writes its file, but no process has the name the helper looks for.
    *pc.game.lock().unwrap() = Some(serde_json::json!({
        "proto": 31, "ver": "1.0.0", "sid": "other", "ready": false,
        "name": "Ari", "farm": "", "farm_id": "",
    }));
    pc.wait("Steam", 20, |l| l["steam"]["on"] == true);
    pc.quit();
    wait_for("the end of the helper", 45, || pc.worker().is_none());
}

#[test]
fn an_invitation_outlives_steam_and_the_helper() {
    let steam = FakeSteam::new();
    let (mut host, mut guest) = (steam.computer(1), steam.computer(2));
    host.play(Some("Sunny"));
    host.choose("host", "", "invite");
    let hosting = |l: &serde_json::Value| l["state"] == "hosting" && l["steam"]["on"] == true;
    host.wait("hosting", 15, hosting);
    // Invited beside the session, as the game asks for it.
    let session = serde_json::json!({
        "seq": 1, "nonce": 1, "mode": "host", "port": host.port, "access": "invite",
    });
    put(
        &host.ipc,
        "control",
        &serde_json::json!({
            "seq": 9, "nonce": 9, "mode": "invite", "addr": GUEST, "session": session,
        }),
    );
    let invited = steam.0.path().join("steam/76561197960287932.invited");
    wait_for("invitation", 10, || invited.exists());

    steam.run(false);
    host.wait("Steam's end", 10, |l| l["steam"]["on"] != true);
    steam.run(true);
    host.wait("Steam again", 30, hosting);
    let old = host.worker().unwrap();
    let _ = Command::new("kill").arg(old.to_string()).status();
    wait_for("new worker", 10, || host.worker().is_some_and(|w| w != old));
    host.wait("hosting again", 20, hosting);

    guest.play(Some("Sunny"));
    guest.wait("Steam", 15, |l| l["steam"]["on"] == true);
    guest.choose("join", HOST, "");
    guest.wait("connection", 15, |l| l["state"] == "connected");
}
