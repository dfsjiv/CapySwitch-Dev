//! The Windows x64 fork has one pinned channel. This module runs before the
//! account store opens. No credentials, renderer-provided URLs or paths are used.
use crate::{data::limited, state::VERSION, Fail, Result};
use base64::{engine::general_purpose::STANDARD as B64, Engine};
use reqwest::{blocking::Client, redirect::Policy, Url};
use ring::signature::{RsaPublicKeyComponents, RSA_PKCS1_2048_8192_SHA256};
use semver::Version;
use serde::Deserialize;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{
    ffi::OsString,
    fs::{self, File, OpenOptions},
    io::{Read, Write},
    os::windows::{ffi::OsStrExt, fs::OpenOptionsExt},
    path::Path,
    process::{self, Command},
    sync::OnceLock,
    time::{Duration, Instant},
};
use windows_sys::Win32::Storage::FileSystem::{ReplaceFileW, FILE_SHARE_READ};

mod progress;

pub const REPOSITORY: &str = "https://github.com/dfsjiv/CapySwitch-Dev";
const PUBLIC_KEY: &str = include_str!("update-key.b64");
const MANIFEST: &str = "capyswitch-windows-x64.json";
const MAX_SIZE: u64 = 64 * 1024 * 1024;
const INVALID: &str = "更新签名或文件校验失败，已停止更新。";
const NETWORK: &str = "暂时无法连接 GitHub，请稍后重试。";
const FAILED: &str = "更新未完成，请检查程序目录写入权限。";
static STATUS: OnceLock<&'static str> = OnceLock::new();

pub fn status() -> &'static str {
    STATUS.get().copied().unwrap_or("disabled")
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Envelope {
    payload: String,
    signature: String,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Release {
    schema: u32,
    repository: String,
    platform: String,
    version: String,
    size: u64,
    sha256: String,
}

impl Release {
    fn parse(envelope: &[u8], public_key: &str) -> Result<Self> {
        let doc: Envelope = serde_json::from_slice(envelope).map_err(|_| INVALID)?;
        let decode = |s: &str| B64.decode(s).map_err(|_| INVALID);
        let payload = decode(&doc.payload)?;
        let n = decode(public_key.trim())?;
        let signature = decode(&doc.signature)?;
        if n.len() != 384 || signature.len() != n.len() {
            return Err(INVALID.into());
        }
        RsaPublicKeyComponents {
            n: n.as_slice(),
            e: &[1, 0, 1][..],
        }
        .verify(&RSA_PKCS1_2048_8192_SHA256, &payload, &signature)
        .map_err(|_| INVALID)?;
        Self::from_payload(&payload)
    }

    fn from_payload(bytes: &[u8]) -> Result<Self> {
        let release: Self = serde_json::from_slice(bytes).map_err(|_| INVALID)?;
        let version = Version::parse(&release.version).map_err(|_| INVALID)?;
        if release.schema != 1
            || release.repository != "dfsjiv/CapySwitch-Dev"
            || release.platform != "windows-x64"
            || !version.pre.is_empty()
            || !version.build.is_empty()
            || release.version != version.to_string()
            || !(1..=MAX_SIZE).contains(&release.size)
            || release.sha256.len() != 64
            || !release
                .sha256
                .bytes()
                .all(|c| c.is_ascii_hexdigit() && !c.is_ascii_uppercase())
        {
            return Err(INVALID.into());
        }
        Ok(release)
    }

    fn compare(&self, current: &str) -> Result<i8> {
        let parse = |s| Version::parse(s).map_err(|_| INVALID);
        Ok(parse(&self.version)?.cmp_precedence(&parse(current)?) as i8)
    }

    fn url(&self) -> String {
        format!(
            "{REPOSITORY}/releases/download/capyswitch-v{}/CapySwitch.exe",
            self.version
        )
    }

    fn notes(&self) -> String {
        format!("{REPOSITORY}/releases/tag/capyswitch-v{}", self.version)
    }

    fn verify(&self, mut source: impl Read) -> Result<()> {
        let mut digest = Sha256::new();
        let bytes = std::io::copy(&mut source.by_ref().take(self.size + 1), &mut digest)?;
        if bytes != self.size || format!("{:x}", digest.finalize()) != self.sha256 {
            return Err(INVALID.into());
        }
        Ok(())
    }
}

fn github(url: &Url) -> bool {
    url.scheme() == "https"
        && url.port_or_known_default() == Some(443)
        && url.username().is_empty()
        && url.password().is_none()
        && matches!(
            url.host_str(),
            Some(
                "github.com"
                    | "release-assets.githubusercontent.com"
                    | "objects.githubusercontent.com"
            )
        )
}

fn network(_: reqwest::Error) -> Fail {
    Fail::new("UPDATE_NETWORK", NETWORK)
}

fn client() -> Result<Client> {
    Client::builder()
        .https_only(true)
        .user_agent("CapySwitch-Dev")
        .referer(false)
        .connect_timeout(Duration::from_secs(5))
        .timeout(Duration::from_secs(90))
        .retry(reqwest::retry::never())
        .redirect(Policy::custom(|attempt| {
            if attempt.previous().len() < 5 && github(attempt.url()) {
                attempt.follow()
            } else {
                attempt.error("Unexpected release redirect")
            }
        }))
        .build()
        .map_err(network)
}

fn latest(client: &Client) -> Result<Release> {
    let response = client
        .get(format!("{REPOSITORY}/releases/latest/download/{MANIFEST}"))
        .header("Cache-Control", "no-cache")
        .timeout(Duration::from_secs(7))
        .send()
        .and_then(|r| r.error_for_status())
        .map_err(network)?;
    Release::parse(&limited(response, 16 * 1024)?, PUBLIC_KEY)
}

pub fn check() -> Result<Value> {
    let release = latest(&client()?)?;
    Ok(
        json!({"ok":true,"latestVersion":release.version,"release":release.notes(),
        "comparison":release.compare(VERSION)?,"automatic":true}),
    )
}

fn download(
    client: &Client,
    release: &Release,
    folder: &Path,
    show: bool,
) -> Result<tempfile::TempPath> {
    let mut tmp = tempfile::Builder::new()
        .prefix(".capyswitch-")
        .suffix(".tmp")
        .tempfile_in(folder)?;
    let progress = progress::Download::new(show, &release.version, release.size);
    let mut response = client
        .get(release.url())
        .send()
        .and_then(|r| r.error_for_status())
        .map_err(network)?;
    if response.content_length().is_some_and(|n| n != release.size) {
        return Err(INVALID.into());
    }
    let mut received = 0;
    let mut buffer = [0u8; 64 * 1024];
    loop {
        let n = response.read(&mut buffer).map_err(|_| NETWORK)?;
        if n == 0 {
            break;
        }
        received += n as u64;
        if received > release.size {
            return Err(INVALID.into());
        }
        progress.update(received, release.size)?;
        tmp.write_all(&buffer[..n])?;
    }
    if received != release.size {
        return Err(INVALID.into());
    }
    tmp.as_file().sync_all()?;
    progress.update(received, release.size)?;
    Ok(tmp.into_temp_path())
}

fn wide(path: &Path) -> Vec<u16> {
    path.as_os_str().encode_wide().chain(Some(0)).collect()
}

// Use a new backup path for each transaction. ReplaceFile can leave the old
// image at the backup path on certain errors, so repair that case as well.
fn install(
    target: &Path,
    staged: &Path,
    release: &Release,
    launch: impl FnOnce(&Path) -> Result<()>,
) -> Result<()> {
    // Reject corrupt downloads before touching the running image.
    release.verify(File::open(staged)?)?;
    let parent = target.parent().ok_or(FAILED)?;
    let backup = parent.join(format!(".capyswitch-{}.previous", uuid::Uuid::new_v4()));
    let (dest, src, prev) = (wide(target), wide(staged), wide(&backup));
    // SAFETY: all three paths are live, NUL-terminated UTF-16 buffers. The
    // optional flags and reserved parameters are zero as required by Win32.
    let replaced = unsafe {
        ReplaceFileW(
            dest.as_ptr(),
            src.as_ptr(),
            prev.as_ptr(),
            0,
            std::ptr::null(),
            std::ptr::null(),
        )
    };
    if replaced == 0 {
        if !target.try_exists()? && backup.try_exists()? {
            fs::rename(&backup, target)?;
        }
        return Err(FAILED.into());
    }
    let result = (|| {
        // Deny writes and path replacement between the final hash and CreateProcess.
        let image = OpenOptions::new()
            .read(true)
            .share_mode(FILE_SHARE_READ)
            .open(target)?;
        release.verify(&image)?;
        launch(target)
    })();
    if let Err(error) = result {
        crate::data::retry_file_op(|| fs::rename(&backup, target))?;
        return Err(error);
    }
    // Retain one previous build. A failed tidy-up leaves the unique backup intact.
    let named = target.with_extension("exe.capyswitch-previous");
    if !named.exists() || managed_image(&named) {
        let _ = fs::rename(&backup, named);
    }
    Ok(())
}

fn managed_image(path: &Path) -> bool {
    use std::os::windows::fs::MetadataExt;
    let Ok(m) = path.symlink_metadata() else {
        return false;
    };
    if !m.is_file() || m.file_attributes() & 0x400 != 0 || m.len() > MAX_SIZE {
        return false;
    }
    let pin = PUBLIC_KEY.trim().as_bytes();
    File::open(path)
        .ok()
        .and_then(|f| limited(f, MAX_SIZE as usize).ok())
        .is_some_and(|data| {
            data.starts_with(b"MZ") && data.windows(pin.len()).any(|bytes| bytes == pin)
        })
}

// Exercise the new executable's loader and version handshake without opening
// the account store. A failed probe restores the previous build.
fn probe(exe: &Path, expected: &str) -> Result<()> {
    let mut child = Command::new(exe)
        .args(["--capyswitch-update-probe", expected])
        .spawn()?;
    let start = Instant::now();
    loop {
        if let Some(status) = child.try_wait()? {
            return if status.code() == Some(42) {
                Ok(())
            } else {
                Err(FAILED.into())
            };
        }
        if start.elapsed() > Duration::from_secs(12) {
            let _ = child.kill();
            let _ = child.wait();
            return Err(FAILED.into());
        }
        std::thread::sleep(Duration::from_millis(60));
    }
}

#[derive(PartialEq, Eq, Clone, Copy)]
enum Mode {
    Launch,
    Check,
    UpdateOnly,
}

fn run(exe: &Path, mode: Mode, args: &[OsString]) -> Result<bool> {
    let client = client()?;
    let release = latest(&client)?;
    if release.compare(VERSION)? <= 0 {
        return Ok(false);
    }
    if mode == Mode::Check {
        return Ok(true);
    }
    let interactive = mode == Mode::Launch
        && !args.iter().any(|arg| arg == "--smoke-test")
        && !args
            .iter()
            .any(|arg| arg == "--capyswitch-startup" || arg == "--coding-auth-startup");
    let path = download(&client, &release, exe.parent().ok_or(FAILED)?, interactive)?;
    install(exe, &path, &release, |path| {
        probe(path, &release.version)?;
        if mode == Mode::Launch {
            Command::new(path)
                .arg("--capyswitch-updated")
                .args(args)
                .spawn()?;
        }
        Ok(())
    })?;
    Ok(true)
}

fn lock(exe: &Path) -> Result<File> {
    let path = exe.with_extension("exe.capyswitch-lock");
    let guard = OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .truncate(false)
        .open(path)?;
    fs2::FileExt::try_lock_exclusive(&guard).map_err(|_| Fail::new("UPDATE_BUSY", FAILED))?;
    Ok(guard)
}

fn attempt(exe: &Path, mode: Mode, args: &[OsString]) -> Result<Option<File>> {
    let guard = match lock(exe) {
        Ok(file) => file,
        // A second normal launch must still reach Tauri's existing-instance handler.
        Err(e) if e.code == "UPDATE_BUSY" && mode == Mode::Launch => {
            let file = File::open(exe.with_extension("exe.capyswitch-lock"))?;
            fs2::FileExt::lock_shared(&file)?;
            return Ok(Some(file));
        }
        Err(e) => return Err(e),
    };
    let status = if args.iter().any(|s| s == "--capyswitch-updated") {
        "updated"
    } else if args.iter().any(|s| s == "--skip-update")
        || exe.with_extension("exe.no-update").exists()
    {
        if mode == Mode::UpdateOnly {
            process::exit(4);
        }
        "disabled"
    } else {
        match run(exe, mode, args) {
            Ok(true) => process::exit(if mode == Mode::Launch { 0 } else { 11 }),
            Ok(false) => "current",
            Err(err) if mode == Mode::UpdateOnly => return Err(err),
            Err(err) if err.code == "UPDATE_NETWORK" => "offline",
            Err(err) if err.code == "UPDATE_CANCELLED" => "cancelled",
            Err(_) => "failed",
        }
    };
    if mode == Mode::UpdateOnly {
        process::exit(0);
    }
    let _ = STATUS.set(status);
    fs2::FileExt::unlock(&guard)?;
    fs2::FileExt::lock_shared(&guard)?;
    Ok(Some(guard))
}

// The publisher runs this on the actual signed assets before uploading.
fn verify_local() -> Result<()> {
    let exe = std::env::current_exe()?;
    let manifest = exe.with_file_name(MANIFEST);
    let release = Release::parse(&limited(File::open(manifest)?, 16 * 1024)?, PUBLIC_KEY)?;
    if release.version != VERSION {
        return Err(INVALID.into());
    }
    release.verify(File::open(exe)?)
}

pub fn startup() -> Option<File> {
    let args: Vec<OsString> = std::env::args_os().skip(1).collect();
    let has = |flag: &str| args.iter().any(|arg| arg == flag);
    if has("--verify-update") {
        process::exit(if verify_local().is_ok() { 0 } else { 2 });
    }
    if has("--capyswitch-update-probe") {
        process::exit(if args.len() == 2 && args[1] == VERSION {
            42
        } else {
            2
        });
    }
    let mode = if has("--check-update") {
        Mode::Check
    } else if has("--update-only") {
        Mode::UpdateOnly
    } else {
        Mode::Launch
    };
    // The explicit paired switches exercise a real upgrade in an isolated
    // smoke profile. The child inherits --smoke-test even on older releases.
    let smoke = has("--smoke-test");
    if has("--with-update-check") && !smoke {
        process::exit(4);
    }
    if (smoke && !has("--with-update-check")) || has("--verify-store") || cfg!(debug_assertions) {
        if mode != Mode::Launch {
            process::exit(4);
        }
        return None;
    }
    let Ok(exe) = std::env::current_exe() else {
        if mode != Mode::Launch {
            process::exit(2);
        }
        return None;
    };
    if mode == Mode::Check {
        process::exit(match run(&exe, mode, &args) {
            Ok(true) => 10,
            Ok(false) => 0,
            Err(_) => 2,
        });
    }
    match attempt(&exe, mode, &args) {
        Ok(guard) => guard,
        Err(e) if mode == Mode::UpdateOnly => {
            process::exit(if e.code == "UPDATE_BUSY" { 3 } else { 2 })
        }
        Err(_) => {
            let _ = STATUS.set("failed");
            None
        }
    }
}

#[cfg(test)]
mod tests;
