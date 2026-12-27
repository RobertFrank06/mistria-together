//! The background companion with a stand-in for Steam's library: Steam stays open
//! while the game gives signs of life, and the program that opened it ends after the
//! game did (Steam counts the game as running for as long as that program lives).
#![cfg(target_os = "linux")]

use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::time::{Duration, Instant};

const LIBRARY: &str = r#"
#include <stdint.h>
#include <stdbool.h>
static int thing;
int SteamAPI_InitFlat(char *e) { return 0; }
void SteamAPI_Shutdown(void) {}
int32_t SteamAPI_GetHSteamPipe(void) { return 1; }
void SteamAPI_ManualDispatch_Init(void) {}
void SteamAPI_ManualDispatch_RunFrame(int32_t p) {}
bool SteamAPI_ManualDispatch_GetNextCallback(int32_t p, void *m) { return false; }
void SteamAPI_ManualDispatch_FreeLastCallback(int32_t p) {}
void *SteamAPI_SteamNetworkingMessages_SteamAPI_v002(void) { return &thing; }
void *SteamAPI_SteamFriends_v018(void) { return &thing; }
void *SteamAPI_SteamUser_v023(void) { return &thing; }
void *SteamAPI_SteamNetworkingUtils_SteamAPI_v004(void) { return &thing; }
void SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess(void *s) {}
uint64_t SteamAPI_ISteamUser_GetSteamID(void *s) { return 76561197960287930ull; }
void SteamAPI_SteamNetworkingIdentity_SetSteamID64(void *i, uint64_t v) {}
uint64_t SteamAPI_SteamNetworkingIdentity_GetSteamID64(const void *i) { return 0; }
int SteamAPI_ISteamNetworkingMessages_SendMessageToUser(void *s) { return 1; }
int SteamAPI_ISteamNetworkingMessages_ReceiveMessagesOnChannel(void *s) { return 0; }
void SteamAPI_SteamNetworkingMessage_t_Release(void *m) {}
bool SteamAPI_ISteamNetworkingMessages_AcceptSessionWithUser(void *s, const void *i) { return true; }
bool SteamAPI_ISteamNetworkingMessages_CloseSessionWithUser(void *s, const void *i) { return true; }
bool SteamAPI_ISteamFriends_SetRichPresence(void *s, const char *k, const char *v) { return true; }
const char *SteamAPI_ISteamFriends_GetFriendRichPresence(void *s, uint64_t f, const char *k) { return ""; }
int SteamAPI_ISteamFriends_GetFriendCount(void *s, int f) { return 0; }
uint64_t SteamAPI_ISteamFriends_GetFriendByIndex(void *s, int i, int f) { return 0; }
const char *SteamAPI_ISteamFriends_GetFriendPersonaName(void *s, uint64_t f) { return ""; }
int SteamAPI_ISteamFriends_GetFriendPersonaState(void *s, uint64_t f) { return 0; }
bool SteamAPI_ISteamFriends_HasFriend(void *s, uint64_t f, int x) { return false; }
bool SteamAPI_ISteamFriends_GetFriendGamePlayed(void *s, uint64_t f, void *g) { return false; }
bool SteamAPI_ISteamFriends_InviteUserToGame(void *s, uint64_t f, const char *c) { return true; }
"#;

struct Stop(Child);

impl Drop for Stop {
    fn drop(&mut self) {
        for worker in workers(self.0.id()) {
            let _ = Command::new("kill").arg(worker.to_string()).status();
        }
        let _ = self.0.kill();
        let _ = self.0.wait();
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

fn beat(ipc: &Path, hb: u32) {
    let text = format!(r#"{{"proto":30,"ver":"1.0.0","sid":"1","hb":{hb},"ready":false}}"#);
    std::fs::write(ipc.join("game.tmp"), text).unwrap();
    std::fs::rename(ipc.join("game.tmp"), ipc.join("game.json")).unwrap();
}

fn log_of(home: &Path) -> String {
    let log: PathBuf = home.join(".local/share/mistria-together/companion.log");
    std::fs::read_to_string(log).unwrap_or_default()
}

fn wait_for(what: &str, secs: u64, mut done: impl FnMut() -> bool) {
    let start = Instant::now();
    while !done() {
        assert!(start.elapsed() < Duration::from_secs(secs), "no {what}");
        std::thread::sleep(Duration::from_millis(200));
    }
}

#[test]
fn steam_is_open_while_the_game_runs_and_let_go_after() {
    let temp = tempfile::tempdir().unwrap();
    let home = temp.path();
    let (source, library) = (home.join("steam.c"), home.join("libsteam_api.so"));
    std::fs::write(&source, LIBRARY).unwrap();
    let built = Command::new("cc")
        .args(["-shared", "-fPIC", "-w", "-o"])
        .args([&library, &source])
        .status();
    assert!(built.is_ok_and(|s| s.success()), "a C compiler is needed");
    let ipc = home.join(".local/share/FieldsOfMistria/mod_data/mistria_together/ipc");
    std::fs::create_dir_all(&ipc).unwrap();

    let companion = Stop(
        Command::new(env!("CARGO_BIN_EXE_mistria-together"))
            .arg("daemon")
            .env("HOME", home)
            .env_remove("XDG_DATA_HOME")
            .env_remove("XDG_CONFIG_HOME")
            .env_remove("MISTRIA_TOGETHER_STEAM")
            .env("MISTRIA_TOGETHER_STEAM_LIB", &library)
            .env("MISTRIA_TOGETHER_BEACON_PORT", "27999")
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()
            .unwrap(),
    );
    let mut hb = 0;
    wait_for("Steam", 20, || {
        hb += 1;
        beat(&ipc, hb);
        log_of(home).contains("steam: open")
    });
    let first = workers(companion.0.id());
    assert_eq!(first.len(), 1, "one program does the work");

    // Longer at the title than the companion waits for a sign of life.
    for _ in 0..18 {
        hb += 1;
        beat(&ipc, hb);
        std::thread::sleep(Duration::from_secs(1));
    }
    assert!(!log_of(home).contains("steam: closed"), "{}", log_of(home));

    // The game ends: Steam is closed, then the program that had it open goes too.
    wait_for("fresh program", 60, || {
        let now = workers(companion.0.id());
        now.len() == 1 && now != first
    });
    // The new one goes on in the same log and finds the next game.
    wait_for("second Steam", 20, || {
        hb += 1;
        beat(&ipc, hb);
        log_of(home).matches("steam: open").count() == 2
    });
}
