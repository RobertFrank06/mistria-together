//! Steam's side of [`crate::tunnel`]: messages between two Steam accounts over
//! Valve's network, invitations, and which friends are hosting.
//!
//! The library is the one that came with the game, loaded while running. It is
//! not linked and not shipped: without it, or without Steam, everything but
//! joining through Steam works as before.
//!
//! While this is open Steam counts the player as in the game, so it is opened
//! only while the game runs.

use crate::log;
use crate::tunnel::{Event, Sent, Tunnel, Wire};
use anyhow::{anyhow, bail, Context, Result};
use libloading::Library;
use std::collections::{HashMap, HashSet};
use std::ffi::{c_char, c_int, c_void, CStr, CString};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use tokio::sync::mpsc;

/// What an address in the menu, an invitation or "Join Game" starts with.
pub const SCHEME: &str = "steam:";
/// The rich presence entry that tells friends which farm is open.
const FARM_KEY: &CStr = c"mt_farm";
const CONNECT_KEY: &CStr = c"connect";
/// Present when the farm asks for a password.
const LOCKED_KEY: &CStr = c"mt_locked";

const STREAM_CHANNEL: c_int = 0;
const DATAGRAM_CHANNEL: c_int = 1;
/// Is your farm open? Friends' games ask each other, because the rich presence of
/// a second program beside the game does not reach every friend.
const ASK_CHANNEL: c_int = 2;
const QUESTION: &[u8] = b"?";
/// Followed by `1` (password) or `0`, and the farm's name.
const ANSWER: u8 = b'!';
/// Three questions without an answer: closed, or not for this player.
const ANSWER_LASTS: Duration = Duration::from_secs(8);
const SEND_UNRELIABLE_NO_DELAY: c_int = 5;
const SEND_RELIABLE_NO_NAGLE: c_int = 9;
const RESULT_OK: c_int = 1;
const RESULT_LIMIT_EXCEEDED: c_int = 25;
const FRIEND_IMMEDIATE: c_int = 4;

const JOIN_REQUESTED: c_int = 337;
/// Steam itself is closing (`SteamShutdown_t`).
const STEAM_CLOSES: c_int = 704;
const SESSION_REQUEST: c_int = 1251;
const SESSION_FAILED: c_int = 1252;
/// Where `SteamNetConnectionInfo_t` holds the reason and its text.
const FAILED_REASON: usize = 180;
const FAILED_TEXT: usize = 184;

/// The number in `steam:<number>`.
pub fn parse_address(addr: &str) -> Option<u64> {
    let id: u64 = addr.trim().strip_prefix(SCHEME)?.parse().ok()?;
    // An individual account in the public universe.
    (id >> 52 == 0x011).then_some(id)
}

pub fn address(player: u64) -> String {
    format!("{SCHEME}{player}")
}

/// The game's own copy of the library.
pub fn library() -> Option<PathBuf> {
    if let Some(path) = std::env::var_os("MISTRIA_TOGETHER_STEAM_LIB") {
        return Some(PathBuf::from(path)).filter(|p| p.is_file());
    }
    let name = if cfg!(windows) {
        "steam_api64.dll"
    } else if cfg!(target_os = "macos") {
        "libsteam_api.dylib"
    } else {
        "libsteam_api.so"
    };
    crate::install::game_folders()
        .into_iter()
        .map(|dir| dir.join(name))
        .find(|p| p.is_file())
}

#[repr(C, align(8))]
#[derive(Clone, Copy)]
struct Identity([u8; 136]);

#[repr(C)]
struct CallbackMsg {
    user: i32,
    id: c_int,
    data: *const u8,
    size: c_int,
}

/// The start of `SteamNetworkingMessage_t`; the rest is only the library's.
#[repr(C)]
struct Incoming {
    data: *const u8,
    size: c_int,
    conn: u32,
    from: Identity,
}

type Ptr = *mut c_void;

macro_rules! api {
    ($($field:ident = $symbol:literal: fn($($arg:ty),*) $(-> $ret:ty)?;)*) => {
        struct Api {
            $($field: unsafe extern "C" fn($($arg),*) $(-> $ret)?,)*
            messages: Ptr,
            friends: Ptr,
            _library: Library,
        }

        impl Api {
            /// # Safety
            /// `library` must be Steam's: its functions are taken at their word.
            unsafe fn load(library: Library) -> Result<Api> {
                Ok(Api {
                    $($field: *library
                        .get(concat!($symbol, "\0").as_bytes())
                        .with_context(|| format!("the game's Steam library has no {}", $symbol))?,)*
                    messages: std::ptr::null_mut(),
                    friends: std::ptr::null_mut(),
                    _library: library,
                })
            }
        }
    };
}

api! {
    init = "SteamAPI_InitFlat": fn(*mut c_char) -> c_int;
    shutdown = "SteamAPI_Shutdown": fn();
    pipe = "SteamAPI_GetHSteamPipe": fn() -> i32;
    dispatch_init = "SteamAPI_ManualDispatch_Init": fn();
    run_frame = "SteamAPI_ManualDispatch_RunFrame": fn(i32);
    next_callback = "SteamAPI_ManualDispatch_GetNextCallback": fn(i32, *mut CallbackMsg) -> bool;
    free_callback = "SteamAPI_ManualDispatch_FreeLastCallback": fn(i32);
    get_messages = "SteamAPI_SteamNetworkingMessages_SteamAPI_v002": fn() -> Ptr;
    get_friends = "SteamAPI_SteamFriends_v018": fn() -> Ptr;
    get_user = "SteamAPI_SteamUser_v023": fn() -> Ptr;
    get_utils = "SteamAPI_SteamNetworkingUtils_SteamAPI_v004": fn() -> Ptr;
    init_relay = "SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess": fn(Ptr);
    steam_id = "SteamAPI_ISteamUser_GetSteamID": fn(Ptr) -> u64;
    set_identity = "SteamAPI_SteamNetworkingIdentity_SetSteamID64": fn(*mut Identity, u64);
    get_identity = "SteamAPI_SteamNetworkingIdentity_GetSteamID64": fn(*const Identity) -> u64;
    send = "SteamAPI_ISteamNetworkingMessages_SendMessageToUser":
        fn(Ptr, *const Identity, *const c_void, u32, c_int, c_int) -> c_int;
    receive = "SteamAPI_ISteamNetworkingMessages_ReceiveMessagesOnChannel":
        fn(Ptr, c_int, *mut *mut Incoming, c_int) -> c_int;
    release = "SteamAPI_SteamNetworkingMessage_t_Release": fn(*mut Incoming);
    accept = "SteamAPI_ISteamNetworkingMessages_AcceptSessionWithUser": fn(Ptr, *const Identity) -> bool;
    close = "SteamAPI_ISteamNetworkingMessages_CloseSessionWithUser": fn(Ptr, *const Identity) -> bool;
    set_presence = "SteamAPI_ISteamFriends_SetRichPresence": fn(Ptr, *const c_char, *const c_char) -> bool;
    get_presence = "SteamAPI_ISteamFriends_GetFriendRichPresence": fn(Ptr, u64, *const c_char) -> *const c_char;
    friend_count = "SteamAPI_ISteamFriends_GetFriendCount": fn(Ptr, c_int) -> c_int;
    friend_at = "SteamAPI_ISteamFriends_GetFriendByIndex": fn(Ptr, c_int, c_int) -> u64;
    friend_name = "SteamAPI_ISteamFriends_GetFriendPersonaName": fn(Ptr, u64) -> *const c_char;
    friend_state = "SteamAPI_ISteamFriends_GetFriendPersonaState": fn(Ptr, u64) -> c_int;
    has_friend = "SteamAPI_ISteamFriends_HasFriend": fn(Ptr, u64, c_int) -> bool;
    friend_game = "SteamAPI_ISteamFriends_GetFriendGamePlayed": fn(Ptr, u64, *mut [u64; 3]) -> bool;
    invite = "SteamAPI_ISteamFriends_InviteUserToGame": fn(Ptr, u64, *const c_char) -> bool;
}

// The two pointers are Steam's global interface objects, which may be used from
// any thread between init and shutdown.
unsafe impl Send for Api {}
unsafe impl Sync for Api {}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Friend {
    pub id: u64,
    pub name: String,
    /// In Fields of Mistria right now.
    pub playing: bool,
    pub online: bool,
    /// The farm that is open to friends, if any (its name is empty when it is
    /// locked).
    pub farm: Option<String>,
    pub locked: bool,
}

/// Steam's calls, shared by the thread that polls and whoever sends. Closed by
/// `Steam::drop`; a call after that does nothing.
struct Shared {
    api: Api,
    app: u64,
    /// Players whose farm this side went to: their answers are welcome. Not those who
    /// came to this one: they would get in uninvited another time.
    dialed: Mutex<HashSet<u64>>,
    /// A farm is open.
    open: AtomicBool,
    /// Only to friends who were invited.
    invite_only: AtomicBool,
    invited: Mutex<HashSet<u64>>,
    /// What friends are told who may see the farm: whether it is locked, its name.
    farm: Mutex<(bool, String)>,
    /// What friends answered, and when.
    heard: Mutex<HashMap<u64, (Instant, bool, String)>>,
    /// Told once in the log.
    refused: Mutex<HashSet<u64>>,
    /// Steam said that it closes.
    closing: AtomicBool,
}

struct Link(std::sync::RwLock<Option<Shared>>);

impl Wire for Link {
    fn send(&self, to: u64, reliable: bool, data: &[u8]) -> Sent {
        let guard = self.0.read().unwrap();
        let Some(s) = guard.as_ref() else {
            return Sent::Gone;
        };
        let (flags, channel) = if reliable {
            (SEND_RELIABLE_NO_NAGLE, STREAM_CHANNEL)
        } else {
            (SEND_UNRELIABLE_NO_DELAY, DATAGRAM_CHANNEL)
        };
        if crate::tunnel::from_guest(data) {
            s.dialed.lock().unwrap().insert(to);
        }
        match s.send(to, data, flags, channel) {
            RESULT_OK => Sent::Ok,
            RESULT_LIMIT_EXCEEDED => Sent::Full,
            _ => Sent::Gone,
        }
    }
}

fn text(ptr: *const c_char) -> String {
    if ptr.is_null() {
        return String::new();
    }
    unsafe { CStr::from_ptr(ptr) }
        .to_string_lossy()
        .into_owned()
}

/// A string in a buffer that may or may not end with a zero.
fn text_in(bytes: &[u8]) -> String {
    let end = bytes.iter().position(|b| *b == 0).unwrap_or(bytes.len());
    String::from_utf8_lossy(&bytes[..end]).into_owned()
}

impl Shared {
    fn identity(&self, player: u64) -> Identity {
        let mut id = Identity([0; 136]);
        unsafe { (self.api.set_identity)(&mut id, player) };
        id
    }

    fn send(&self, to: u64, data: &[u8], flags: c_int, channel: c_int) -> c_int {
        let to = self.identity(to);
        unsafe {
            (self.api.send)(
                self.api.messages,
                &to,
                data.as_ptr().cast(),
                data.len() as u32,
                flags,
                channel,
            )
        }
    }

    fn is_friend(&self, player: u64) -> bool {
        unsafe { (self.api.has_friend)(self.api.friends, player, FRIEND_IMMEDIATE) }
    }

    /// A farm is open here and this friend may see and join it.
    fn open_to(&self, player: u64) -> bool {
        self.open.load(Ordering::Relaxed)
            && (!self.invite_only.load(Ordering::Relaxed)
                || self.invited.lock().unwrap().contains(&player))
            && self.is_friend(player)
    }

    /// May play with this side: a friend its farm is open to, or somebody it joined.
    fn welcome(&self, player: u64) -> bool {
        self.dialed.lock().unwrap().contains(&player) || self.open_to(player)
    }

    /// Whoever may not see the farm gets no answer.
    fn asked(&self, from: u64, data: &[u8]) {
        if data == QUESTION {
            if self.open_to(from) {
                let (locked, name) = self.farm.lock().unwrap().clone();
                let mut answer = vec![ANSWER, if locked { b'1' } else { b'0' }];
                answer.extend(name.as_bytes());
                self.send(from, &answer, SEND_RELIABLE_NO_NAGLE, ASK_CHANNEL);
            }
        } else if let [ANSWER, locked, name @ ..] = data {
            if self.is_friend(from) {
                let name = String::from_utf8_lossy(name).chars().take(60).collect();
                let farm = (Instant::now(), *locked == b'1', name);
                self.heard.lock().unwrap().insert(from, farm);
            }
        }
    }

    fn refuse(&self, player: u64, identity: &Identity, data: &[u8]) {
        if !self.is_friend(player) {
            unsafe { (self.api.close)(self.api.messages, identity) };
        } else if let Some(no) = crate::tunnel::refusal(data) {
            // Only told: closing would drop what is still on its way to somebody
            // who was here until now.
            self.send(player, &no, SEND_RELIABLE_NO_NAGLE, STREAM_CHANNEL);
        } else {
            return;
        }
        if self.refused.lock().unwrap().insert(player) {
            log!("steam: turned away a player: not a friend, not invited, or no farm is open");
        }
    }

    /// Everything that arrived since the last call.
    fn poll(&self, pipe: i32, events: &mpsc::UnboundedSender<Event>, joins: &Joins) {
        for channel in [STREAM_CHANNEL, DATAGRAM_CHANNEL, ASK_CHANNEL] {
            loop {
                let mut batch = [std::ptr::null_mut::<Incoming>(); 32];
                let n = unsafe {
                    (self.api.receive)(
                        self.api.messages,
                        channel,
                        batch.as_mut_ptr(),
                        batch.len() as c_int,
                    )
                };
                let n = usize::try_from(n).unwrap_or(0).min(batch.len());
                for &msg in &batch[..n] {
                    let (from, data) = unsafe {
                        let m = &*msg;
                        let size = usize::try_from(m.size).unwrap_or(0);
                        let data = if size == 0 || m.data.is_null() {
                            Vec::new()
                        } else {
                            std::slice::from_raw_parts(m.data, size).to_vec()
                        };
                        ((self.api.get_identity)(&m.from), data)
                    };
                    unsafe { (self.api.release)(msg) };
                    if channel == ASK_CHANNEL {
                        self.asked(from, &data);
                        continue;
                    }
                    if !self.welcome(from) {
                        self.refuse(from, &self.identity(from), &data);
                        continue;
                    }
                    let _ = events.send(Event::Message {
                        from,
                        reliable: channel == STREAM_CHANNEL,
                        data,
                    });
                }
                if n < batch.len() {
                    break;
                }
            }
        }

        unsafe { (self.api.run_frame)(pipe) };
        loop {
            let mut msg = CallbackMsg {
                user: 0,
                id: 0,
                data: std::ptr::null(),
                size: 0,
            };
            if !unsafe { (self.api.next_callback)(pipe, &mut msg) } {
                break;
            }
            let size = usize::try_from(msg.size).unwrap_or(0);
            let data = if size == 0 || msg.data.is_null() {
                Vec::new()
            } else {
                unsafe { std::slice::from_raw_parts(msg.data, size) }.to_vec()
            };
            unsafe { (self.api.free_callback)(pipe) };
            self.callback(msg.id, &data, events, joins);
        }
    }

    fn callback(
        &self,
        id: c_int,
        data: &[u8],
        events: &mpsc::UnboundedSender<Event>,
        joins: &Joins,
    ) {
        let player = |data: &[u8]| -> Option<(Identity, u64)> {
            let id = Identity(data.get(..136)?.try_into().ok()?);
            let number = unsafe { (self.api.get_identity)(&id) };
            Some((id, number))
        };
        match id {
            SESSION_REQUEST => {
                let Some((identity, from)) = player(data) else {
                    return;
                };
                // Any friend may ask; what else they send is looked at in `poll`.
                if self.welcome(from) || self.is_friend(from) {
                    unsafe { (self.api.accept)(self.api.messages, &identity) };
                } else {
                    self.refuse(from, &identity, &[]);
                }
            }
            SESSION_FAILED => {
                let Some((identity, from)) = player(data) else {
                    return;
                };
                let reason = data
                    .get(FAILED_REASON..FAILED_REASON + 4)
                    .map(|b| i32::from_le_bytes(b.try_into().unwrap()))
                    .unwrap_or(0);
                let why = data
                    .get(FAILED_TEXT..FAILED_TEXT + 128)
                    .map(text_in)
                    .unwrap_or_default();
                // Not for a friend who was only asked and runs no Mistria Together.
                if self.dialed.lock().unwrap().contains(&from) {
                    log!("steam: connection lost ({reason}): {why}");
                }
                unsafe { (self.api.close)(self.api.messages, &identity) };
                let _ = events.send(Event::Lost(from));
            }
            STEAM_CLOSES => self.closing.store(true, Ordering::Relaxed),
            JOIN_REQUESTED => {
                // The friend's number, then what they published to connect to.
                let connect = data.get(8..).map(text_in).unwrap_or_default();
                if parse_address(&connect).is_some() {
                    joins.lock().unwrap().push(connect);
                }
            }
            _ => {}
        }
    }
}

type Joins = Arc<Mutex<Vec<String>>>;

/// Steam, open. Dropping it closes it, and Steam no longer shows the game for
/// this program.
pub struct Steam {
    link: Arc<Link>,
    pub me: u64,
    joins: Joins,
    stop: Arc<AtomicBool>,
    thread: Option<std::thread::JoinHandle<()>>,
}

impl Steam {
    /// Open Steam as the game `app`. Fails when Steam is not running or the
    /// account does not own the game.
    pub fn open(library: &Path, app: &str) -> Result<(Steam, mpsc::UnboundedReceiver<Event>)> {
        // How a program that Steam did not start says which game it belongs to.
        std::env::set_var("SteamAppId", app);
        std::env::set_var("SteamGameId", app);
        let mut api = unsafe {
            let lib = Library::new(library)
                .with_context(|| format!("cannot load {}", library.display()))?;
            Api::load(lib)?
        };
        let mut why = [0 as c_char; 1024];
        let result = unsafe { (api.init)(why.as_mut_ptr()) };
        if result != 0 {
            bail!("Steam did not answer: {}", text(why.as_ptr()));
        }
        let (me, pipe) = unsafe {
            (api.dispatch_init)();
            api.messages = (api.get_messages)();
            api.friends = (api.get_friends)();
            let (user, utils) = ((api.get_user)(), (api.get_utils)());
            if [api.messages, api.friends, user, utils]
                .iter()
                .any(|p| p.is_null())
            {
                (api.shutdown)();
                bail!("this version of Steam lacks something needed");
            }
            (api.init_relay)(utils);
            ((api.steam_id)(user), (api.pipe)())
        };
        let link = Arc::new(Link(std::sync::RwLock::new(Some(Shared {
            api,
            app: app.parse().map_err(|_| anyhow!("bad app id {app}"))?,
            dialed: Default::default(),
            open: AtomicBool::new(false),
            invite_only: AtomicBool::new(false),
            invited: Default::default(),
            farm: Default::default(),
            heard: Default::default(),
            refused: Default::default(),
            closing: AtomicBool::new(false),
        }))));
        let (events, receiver) = mpsc::unbounded_channel();
        let joins = Joins::default();
        let stop = Arc::new(AtomicBool::new(false));
        let thread = {
            let (link, joins, stop) = (link.clone(), joins.clone(), stop.clone());
            std::thread::Builder::new()
                .name("steam".into())
                .spawn(move || {
                    while !stop.load(Ordering::Relaxed) {
                        if let Some(s) = link.0.read().unwrap().as_ref() {
                            s.poll(pipe, &events, &joins);
                        }
                        std::thread::sleep(Duration::from_millis(4));
                    }
                })?
        };
        Ok((
            Steam {
                link,
                me,
                joins,
                stop,
                thread: Some(thread),
            },
            receiver,
        ))
    }

    pub fn wire(&self) -> Arc<dyn Wire> {
        self.link.clone()
    }

    fn with<T>(&self, f: impl FnOnce(&Shared) -> T) -> Option<T> {
        self.link.0.read().unwrap().as_ref().map(f)
    }

    /// Show friends the open farm ("Join Game" appears), or close it. One for
    /// invited friends only is open, but not shown.
    pub fn set_farm(&self, farm: Option<&str>, locked: bool, invite_only: bool) {
        self.with(|s| {
            s.open.store(farm.is_some(), Ordering::Relaxed);
            s.invite_only.store(invite_only, Ordering::Relaxed);
            if farm.is_none() {
                s.invited.lock().unwrap().clear();
            }
            s.refused.lock().unwrap().clear();
            let clean: String = farm
                .unwrap_or_default()
                .chars()
                .filter(|c| *c != '\0')
                .take(60)
                .collect();
            *s.farm.lock().unwrap() = (locked, clean.clone());
            let farm = farm.filter(|_| !invite_only);
            let clean = if farm.is_some() { clean } else { String::new() };
            let name = CString::new(clean).unwrap_or_default();
            let connect = CString::new(address(self.me)).unwrap_or_default();
            // Only the farmhands' way in: an empty value removes the entry.
            let connect = if farm.is_some() {
                connect.as_c_str()
            } else {
                c""
            };
            unsafe {
                (s.api.set_presence)(s.api.friends, FARM_KEY.as_ptr(), name.as_ptr());
                let lock = if farm.is_some() && locked { c"1" } else { c"" };
                (s.api.set_presence)(s.api.friends, LOCKED_KEY.as_ptr(), lock.as_ptr());
                (s.api.set_presence)(s.api.friends, CONNECT_KEY.as_ptr(), connect.as_ptr());
            }
        });
    }

    /// Ask the friends who are in the game whether their farm is open.
    pub fn ask(&self, friends: &[Friend]) {
        self.with(|s| {
            for friend in friends.iter().filter(|f| f.playing) {
                s.send(friend.id, QUESTION, SEND_RELIABLE_NO_NAGLE, ASK_CHANNEL);
            }
        });
    }

    pub fn friends(&self) -> Vec<Friend> {
        self.with(|s| unsafe {
            let mut heard = s.heard.lock().unwrap();
            heard.retain(|_, (at, ..)| at.elapsed() < ANSWER_LASTS);
            let n = (s.api.friend_count)(s.api.friends, FRIEND_IMMEDIATE);
            (0..n)
                .map(|i| {
                    let id = (s.api.friend_at)(s.api.friends, i, FRIEND_IMMEDIATE);
                    let mut game = [0u64; 3];
                    let playing = (s.api.friend_game)(s.api.friends, id, &mut game)
                        && game[0] & 0xff_ffff == s.app;
                    let get =
                        |key: &CStr| text((s.api.get_presence)(s.api.friends, id, key.as_ptr()));
                    let shown = playing && parse_address(&get(CONNECT_KEY)) == Some(id);
                    let answer = heard.get(&id);
                    Friend {
                        id,
                        name: text((s.api.friend_name)(s.api.friends, id)),
                        playing,
                        online: (s.api.friend_state)(s.api.friends, id) != 0,
                        farm: answer
                            .map(|(_, _, name)| name.clone())
                            .or_else(|| shown.then(|| get(FARM_KEY))),
                        locked: match answer {
                            Some((_, locked, _)) => *locked,
                            None => shown && !get(LOCKED_KEY).is_empty(),
                        },
                    }
                })
                .collect()
        })
        .unwrap_or_default()
    }

    /// These may come in also when only invited friends may.
    pub fn keep(&self, players: Vec<u64>) {
        self.with(|s| s.invited.lock().unwrap().extend(players));
    }

    /// Send a friend an invitation to this player's farm.
    pub fn invite(&self, friend: u64) -> bool {
        let connect = CString::new(address(self.me)).unwrap_or_default();
        self.with(|s| {
            s.invited.lock().unwrap().insert(friend);
            unsafe { (s.api.invite)(s.api.friends, friend, connect.as_ptr()) }
        })
        .unwrap_or(false)
    }

    /// Steam is closing: whatever is asked of it now fails.
    pub fn closing(&self) -> bool {
        self.with(|s| s.closing.load(Ordering::Relaxed))
            .unwrap_or(true)
    }

    /// Addresses the player chose with "Join Game" or by taking an invitation.
    pub fn take_joins(&self) -> Vec<String> {
        std::mem::take(&mut *self.joins.lock().unwrap())
    }
}

impl Drop for Steam {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
        if let Some(s) = self.link.0.write().unwrap().take() {
            unsafe { (s.api.shutdown)() };
        }
    }
}

// --- the background companion's use of it --------------------------------------------

/// The farm on this computer that Steam friends may join.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Farm {
    /// Of the hub on this computer.
    pub port: u16,
    /// Empty for a locked farm, as in the Nearby list.
    pub name: String,
    pub locked: bool,
}

#[derive(Default)]
struct Door {
    /// The game is running, so Steam may be open.
    game: bool,
    farm: Option<Farm>,
    invite_only: bool,
    invites: Vec<u64>,
    /// Who may come to a farm for invited friends. Kept here and in a file: Steam may
    /// close and this program start anew while the farm stays open.
    invited: HashSet<u64>,
    /// The game's number for the session the invitations belong to.
    session: f64,
    tunnel: Option<Arc<Tunnel>>,
}

#[derive(Default, serde::Serialize, serde::Deserialize)]
struct Invited {
    session: f64,
    players: HashSet<u64>,
}

fn invited_file() -> Option<PathBuf> {
    crate::install::install_dir()
        .ok()
        .map(|d| d.join("invited.json"))
}

impl Door {
    fn keep_invited(&self) {
        if !ENABLED.load(Ordering::Relaxed) {
            return;
        }
        let list = Invited {
            session: self.session,
            players: self.invited.clone(),
        };
        if let (Some(path), Ok(text)) = (invited_file(), serde_json::to_string(&list)) {
            if let Err(e) = std::fs::write(path, text) {
                log!("steam: could not note who is invited: {e}");
            }
        }
    }

    fn hosting(&mut self, session: f64, invite_only: bool) {
        self.invite_only = invite_only;
        if self.session == session {
            return;
        }
        self.session = session;
        if self.farm.is_none() {
            // Another farm, or this program started anew beside an open one.
            self.invited = invited_file()
                .and_then(|p| std::fs::read_to_string(p).ok())
                .and_then(|t| serde_json::from_str::<Invited>(&t).ok())
                .filter(|l| l.session == session)
                .map(|l| l.players)
                .unwrap_or_default();
        }
        self.keep_invited();
    }
}

/// Only the player's own background companion uses Steam: never a test, a
/// relay or a second instance.
static ENABLED: AtomicBool = AtomicBool::new(false);
static DOOR: Mutex<Option<Door>> = Mutex::new(None);

fn door<T>(f: impl FnOnce(&mut Door) -> T) -> T {
    f(DOOR.lock().unwrap().get_or_insert_default())
}

/// Allow this process to use Steam (`MISTRIA_TOGETHER_STEAM=off` forbids it).
pub fn enable() {
    let off = std::env::var("MISTRIA_TOGETHER_STEAM").is_ok_and(|v| v == "off");
    ENABLED.store(!off, Ordering::Relaxed);
}

/// What the session wants from Steam now.
pub fn want(game: bool, farm: Option<Farm>) {
    door(|d| {
        // Closed by the player, not by a game that froze for a moment.
        if game && d.farm.is_some() && farm.is_none() {
            d.invited.clear();
            d.keep_invited();
        }
        d.game = game;
        d.farm = farm;
    });
}

/// The game hosts: the number of its session, and whether only invited friends may join.
pub fn hosting(session: f64, invite_only: bool) {
    door(|d| d.hosting(session, invite_only));
}

/// Who may join: every friend, or only the invited ones.
pub fn invite_only(only: bool) {
    door(|d| d.invite_only = only);
}

pub fn invite(addr: &str) {
    if let Some(id) = parse_address(addr) {
        door(|d| {
            d.invites.push(id);
            d.invited.insert(id);
            d.keep_invited();
        });
    }
}

/// The local address that leads to a friend's farm.
pub async fn gate(player: u64) -> Result<std::net::SocketAddr> {
    let Some(tunnel) = door(|d| d.tunnel.clone()) else {
        bail!("Steam is not connected");
    };
    tunnel.gate(player).await
}

/// The friend in a command line of the game. Steam adds what the friend's farm
/// published when "Join Game" or an invitation has to start the game first.
#[cfg_attr(not(any(target_os = "linux", windows)), allow(dead_code))]
fn launched_for(command_line: &[u8]) -> Option<String> {
    let mut args = command_line
        .split(|b| *b == 0)
        .map(String::from_utf8_lossy)
        .collect::<Vec<_>>();
    if !args.iter().any(|a| a.contains("FieldsOfMistria")) {
        return None;
    }
    args.retain(|a| parse_address(a).is_some());
    args.first().map(|a| a.trim().to_string())
}

/// The friend the game was just started for, if any.
#[cfg(target_os = "linux")]
fn launch_join() -> Option<String> {
    // Not an old start: the companion may have been restarted since.
    const RECENT: f64 = 180.0;
    let uptime = std::fs::read_to_string("/proc/uptime").ok()?;
    let uptime: f64 = uptime.split(' ').next()?.parse().ok()?;
    std::fs::read_dir("/proc")
        .ok()?
        .flatten()
        .find_map(|entry| {
            let dir = entry.path();
            let friend = launched_for(&std::fs::read(dir.join("cmdline")).ok()?)?;
            let stat = std::fs::read_to_string(dir.join("stat")).ok()?;
            // The start time is field 22, in hundredths of a second since boot; the
            // name (field 2) can hold spaces, so count from behind it.
            let started: f64 = stat.rsplit_once(')')?.1.split(' ').nth(20)?.parse().ok()?;
            (uptime - started / 100.0 < RECENT).then_some(friend)
        })
}

#[cfg(windows)]
fn launch_join() -> Option<String> {
    // No window for it, and no "steam:" in the question, which is a command line too.
    const NO_WINDOW: u32 = 0x0800_0000;
    use std::os::windows::process::CommandExt;
    let out = std::process::Command::new("powershell")
        .args(["-NoProfile", "-NonInteractive", "-Command"])
        .arg("Get-CimInstance Win32_Process -Filter \"Name='FieldsOfMistria.exe'\" | Where-Object { ((Get-Date) - $_.CreationDate).TotalSeconds -lt 180 } | ForEach-Object { [Console]::WriteLine($_.CommandLine) }")
        .stdin(std::process::Stdio::null())
        .creation_flags(NO_WINDOW)
        .output()
        .ok()?;
    launched_for(&windows_arguments(&String::from_utf8_lossy(&out.stdout)))
}

/// A Windows command line split at spaces and quotes, as Linux gives it. The
/// friend's address has no spaces, which is all that matters here.
#[cfg_attr(not(windows), allow(dead_code))]
fn windows_arguments(line: &str) -> Vec<u8> {
    line.replace([' ', '"', '\r', '\n'], "\0").into_bytes()
}

/// Other systems do not show another program's command line this simply.
#[cfg(not(any(target_os = "linux", windows)))]
fn launch_join() -> Option<String> {
    None
}

/// The exit code of a companion that ends so that Steam lets go of the game; it is
/// started again at once (`supervise` in `main.rs`).
pub const LET_GO: i32 = 75;

/// Keeps Steam open while the game runs, and the game's menu informed.
pub async fn run(published: crate::bridge::SharedPublished) {
    const RETRY: Duration = Duration::from_secs(15);
    /// Not at once: a game that only froze is found again.
    const LINGER: Duration = Duration::from_secs(20);
    if !ENABLED.load(Ordering::Relaxed) {
        return;
    }
    let mut closed: Option<tokio::time::Instant> = None;
    let mut open: Option<(Steam, Arc<Tunnel>)> = None;
    let mut shown: Option<(Farm, bool)> = None;
    // The game's process was there, so that its end can be told at once.
    let mut process = false;
    let mut next_try = tokio::time::Instant::now();
    let mut told = String::new();
    let mut joins = 0u32;
    let mut turn = 0u32;
    // Once for each run of the game (this program ends with it): one that only froze
    // is not sent to the friend's farm again.
    let mut started = false;
    let mut counted = (0, 0);
    loop {
        tokio::time::sleep(Duration::from_millis(250)).await;
        turn = turn.wrapping_add(1);
        let (game, farm, invites) = door(|d| {
            let farm = d.farm.clone().map(|f| (f, d.invite_only));
            (d.game, farm, std::mem::take(&mut d.invites))
        });

        if open.is_some() && turn.is_multiple_of(2) {
            match crate::process::game_runs() {
                Some(true) => process = true,
                Some(false) if process => {
                    // Steam starts the game again only after this program let go.
                    door(|d| d.tunnel = None);
                    let closing = open.take();
                    let _ = tokio::task::spawn_blocking(move || drop(closing)).await;
                    log!("steam: closed, the game has ended; starting afresh");
                    std::process::exit(LET_GO);
                }
                _ => {}
            }
        }
        if open.as_ref().is_some_and(|(steam, _)| steam.closing()) {
            log!("steam: it is closing; trying again when it is back");
            door(|d| d.tunnel = None);
            published.lock().unwrap().steam = Default::default();
            let closing = open.take();
            let _ = tokio::task::spawn_blocking(move || drop(closing)).await;
            shown = None;
            next_try = tokio::time::Instant::now() + RETRY;
        }

        if !game {
            if open.is_some() {
                door(|d| d.tunnel = None);
                published.lock().unwrap().steam = Default::default();
                let closing = open.take();
                let _ = tokio::task::spawn_blocking(move || drop(closing)).await;
                shown = None;
                log!("steam: closed");
                closed = Some(tokio::time::Instant::now());
            }
            if closed.is_some_and(|t| t.elapsed() > LINGER) {
                log!("the game is gone: starting afresh, so that Steam sees it closed");
                std::process::exit(LET_GO);
            }
            next_try = tokio::time::Instant::now();
            continue;
        }
        closed = None;

        if open.is_none() {
            if tokio::time::Instant::now() < next_try {
                continue;
            }
            next_try = tokio::time::Instant::now() + RETRY;
            // Looked for each time: the game's drive may come later than we do.
            let Some(library) = library() else {
                let why = "the game's Steam library was not found";
                if told != why {
                    log!("steam: {why}; joining works by address only");
                    told = why.into();
                }
                continue;
            };
            let result = tokio::task::spawn_blocking(move || {
                Steam::open(&library, crate::paths::STEAM_APP_ID)
            })
            .await;
            match result {
                Ok(Ok((steam, events))) => {
                    log!("steam: open, friends can be joined");
                    told.clear();
                    let tunnel = Tunnel::start(steam.wire(), events);
                    door(|d| d.tunnel = Some(tunnel.clone()));
                    open = Some((steam, tunnel));
                }
                Ok(Err(e)) => {
                    let why = format!("{e:#}");
                    if why != told {
                        log!("steam: {why}; joining works by address only");
                        told = why;
                    }
                }
                Err(_) => {}
            }
        }
        let Some((steam, tunnel)) = &open else {
            continue;
        };

        if farm != shown {
            log!(
                "steam: {}",
                match &farm {
                    Some((_, false)) => "friends can see the farm",
                    Some((_, true)) => "the farm is open to invited friends",
                    None => "the farm is no longer shown",
                }
            );
            if farm.as_ref().is_some_and(|(_, only)| *only) && shown.is_some() {
                // Who is here already may stay.
                door(|d| {
                    d.invited.extend(tunnel.guests());
                    d.keep_invited();
                });
            }
            steam.keep(door(|d| d.invited.iter().copied().collect()));
            steam.set_farm(
                farm.as_ref().map(|(f, _)| f.name.as_str()),
                farm.as_ref().is_some_and(|(f, _)| f.locked),
                farm.as_ref().is_some_and(|(_, only)| *only),
            );
            tunnel.host(farm.as_ref().map(|(f, _)| f.port));
            shown = farm;
        }
        for friend in invites {
            if !steam.invite(friend) {
                log!("steam: an invitation could not be sent");
            }
        }
        let mut chosen = steam.take_joins();
        if !std::mem::replace(&mut started, true) {
            // Asking Windows takes a second or two.
            chosen.extend(
                tokio::task::spawn_blocking(launch_join)
                    .await
                    .unwrap_or_default(),
            );
        }
        for addr in chosen {
            log!("steam: asked to join {addr}");
            joins += 1;
            let mut p = published.lock().unwrap();
            p.steam.join = addr;
            p.steam.join_n = joins;
        }
        if turn.is_multiple_of(4) {
            // The offline ones too: an invitation waits for them in Steam.
            let mut friends = steam.friends();
            // Not while hosting: nobody looks for a farm then.
            if shown.is_none() && turn.is_multiple_of(12) {
                steam.ask(&friends);
            }
            let count = (
                friends.iter().filter(|f| f.playing).count(),
                friends.iter().filter(|f| f.farm.is_some()).count(),
            );
            if count != counted {
                log!(
                    "steam: {} friends in the game, {} with an open farm",
                    count.0,
                    count.1
                );
                counted = count;
            }
            friends.sort_by_cached_key(|f| {
                (
                    f.farm.is_none(),
                    !f.playing,
                    !f.online,
                    f.name.to_lowercase(),
                )
            });
            friends.truncate(200);
            let mut p = published.lock().unwrap();
            p.steam.on = true;
            p.steam.friends = friends;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn steam_addresses() {
        let id = 76_561_197_960_287_930;
        assert_eq!(parse_address(&address(id)), Some(id));
        assert_eq!(parse_address(" steam:76561197960287930 "), Some(id));
        for bad in [
            "steam:",
            "steam:12",
            "steam:abc",
            "76561197960287930",
            "10.0.0.1",
        ] {
            assert_eq!(parse_address(bad), None, "{bad}");
        }
    }

    #[test]
    fn a_start_for_a_friend_is_recognised() {
        let friend = "steam:76561197960287930";
        let line = |args: &[&str]| args.join("\0").into_bytes();
        for game in ["./FieldsOfMistria", "Z:\\games\\FieldsOfMistria.exe"] {
            assert_eq!(
                launched_for(&line(&[game, friend])).as_deref(),
                Some(friend)
            );
            assert_eq!(launched_for(&line(&[game])), None);
            assert_eq!(launched_for(&line(&[game, "steam:12"])), None);
        }
        let windows = r#""C:\Program Files\FieldsOfMistria.exe" steam:76561197960287930"#;
        assert_eq!(
            launched_for(&windows_arguments(windows)).as_deref(),
            Some(friend)
        );
        // Another program that only names a friend.
        assert_eq!(
            launched_for(&line(&["mistria-together", "steam-test", "--to", friend])),
            None
        );
    }

    #[cfg(target_os = "linux")]
    #[test]
    fn a_running_game_shows_who_it_was_started_for() {
        let friend = "steam:76561197960287931";
        let mut game = std::process::Command::new("sh")
            .args(["-c", "sleep 20; :", "./FieldsOfMistria", friend])
            .spawn()
            .unwrap();
        std::thread::sleep(Duration::from_millis(200));
        let found = launch_join();
        let _ = game.kill();
        let _ = game.wait();
        assert_eq!(found.as_deref(), Some(friend));
    }

    #[test]
    fn layouts_match_steams() {
        assert_eq!(std::mem::size_of::<Identity>(), 136);
        assert_eq!(std::mem::offset_of!(CallbackMsg, data), 8);
        assert_eq!(std::mem::offset_of!(CallbackMsg, size), 16);
        assert_eq!(std::mem::offset_of!(Incoming, from), 16);
    }
}
