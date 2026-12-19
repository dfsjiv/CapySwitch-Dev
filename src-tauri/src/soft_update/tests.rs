use super::*;

// Fixture signed with a disposable test key. The production key must reject it.
fn fixture() -> (String, Value) {
    let data: Value = serde_json::from_str(include_str!("test-vector.json")).unwrap();
    (
        data["public"].as_str().unwrap().to_owned(),
        data["envelope"].clone(),
    )
}

fn release() -> Release {
    let (key, envelope) = fixture();
    Release::parse(envelope.to_string().as_bytes(), &key).unwrap()
}

#[test]
fn accepts_only_pinned_signed_data() {
    let (key, mut envelope) = fixture();
    let parse = |v: &Value, k| Release::parse(v.to_string().as_bytes(), k);
    assert!(parse(&envelope, PUBLIC_KEY).is_err());
    assert!(parse(&envelope, &key).is_ok());
    let payload = envelope["payload"].take();
    envelope["payload"] = json!(B64.encode("different"));
    assert!(parse(&envelope, &key).is_err());
    envelope["payload"] = payload;
    envelope["signature"] = json!(B64.encode([0; 384]));
    assert!(parse(&envelope, &key).is_err());
    assert!(Release::parse(b"{}", PUBLIC_KEY).is_err());
}

#[test]
fn release_is_stable_for_this_channel_and_platform_only() {
    let (_, envelope) = fixture();
    let bytes = B64.decode(envelope["payload"].as_str().unwrap()).unwrap();
    let payload: Value = serde_json::from_slice(&bytes).unwrap();
    for (field, value) in [
        ("repository", json!("someone/other")),
        ("platform", json!("macos-x64")),
        ("schema", json!(2)),
        ("version", json!("1.0.0-beta.1")),
        ("version", json!("1.2.3+untrusted")),
        ("version", json!("../1.2.3")),
        ("size", json!(MAX_SIZE + 1)),
        ("size", json!(0)),
        ("sha256", json!("BAD")),
        ("url", json!("https://example.org/app.exe")),
    ] {
        let mut invalid = payload.clone();
        invalid[field] = value;
        assert!(Release::from_payload(invalid.to_string().as_bytes()).is_err());
    }
    let data = release();
    assert_eq!(data.compare("1.2.3").unwrap(), 0);
    assert_eq!(data.compare("1.2.3+custom").unwrap(), 0);
    assert_eq!(data.compare("1.2.3-dev.2").unwrap(), 1);
    assert_eq!(data.compare("1.10.0").unwrap(), -1);
    assert_eq!(data.url(), "https://github.com/dfsjiv/CapySwitch-Dev/releases/download/capyswitch-v1.2.3/CapySwitch.exe");
}

#[test]
fn requires_exact_bytes_and_size() {
    let data = release();
    assert!(data.verify(&b"sample"[..]).is_ok());
    for other in ["sampl", "Sample", "sample!", ""] {
        assert!(data.verify(other.as_bytes()).is_err());
    }
}

#[test]
fn redirect_is_https_and_github_only() {
    for host in [
        "https://github.com/abc",
        "https://release-assets.githubusercontent.com/x",
        "https://objects.githubusercontent.com/y",
    ] {
        assert!(github(&Url::parse(host).unwrap()));
    }
    for url in [
        "http://github.com/a",
        "https://github.com.example.org",
        "https://x@github.com/",
        "https://github.com:444/",
        "https://localhost/test",
    ] {
        assert!(!github(&Url::parse(url).unwrap()));
    }
}

#[test]
fn swap_is_exclusive_and_preserves_unrelated_data() {
    let dir = tempfile::tempdir().unwrap();
    let target = dir.path().join("CapySwitch.exe");
    let stage = dir.path().join("candidate.tmp");
    let auth = dir.path().join("auth.json");
    fs::write(&auth, "synthetic").unwrap();
    fs::write(&target, "old").unwrap();
    fs::write(&stage, "sample").unwrap();
    let guard = lock(&target).unwrap();
    assert!(lock(&target).is_err());
    install(&target, &stage, &release(), |path| {
        assert_eq!(fs::read(path).unwrap(), b"sample");
        assert!(fs::write(path, b"changed").is_err());
        Ok(())
    })
    .unwrap();
    drop(guard);
    assert!(lock(&target).is_ok());
    assert_eq!(fs::read(&target).unwrap(), b"sample");
    assert_eq!(
        fs::read(target.with_extension("exe.capyswitch-previous")).unwrap(),
        b"old"
    );
    assert_eq!(fs::read(&auth).unwrap(), b"synthetic");
}

#[test]
fn rollback_on_validation_or_startup_failure() {
    let dir = tempfile::tempdir().unwrap();
    let target = dir.path().join("CapySwitch.exe");
    let stage = dir.path().join("candidate.tmp");
    fs::write(&target, "old").unwrap();
    fs::write(&stage, "tamper").unwrap();
    assert!(install(&target, &stage, &release(), |_| panic!("must not run")).is_err());
    assert_eq!(fs::read(&target).unwrap(), b"old");
    fs::write(&stage, "sample").unwrap();
    let mut attempted = false;
    assert!(install(&target, &stage, &release(), |_| {
        attempted = true;
        Err(FAILED.into())
    })
    .is_err());
    assert!(attempted);
    assert_eq!(fs::read(&target).unwrap(), b"old");
    assert!(!target.with_extension("exe.capyswitch-previous").exists());
}
