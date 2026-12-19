#!/usr/bin/env python3
"""Static & contract validator for the Week 8 Dual-App SMS Proxy & Licensing System."""

import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent


def assert_true(cond: bool, msg: str) -> None:
    if not cond:
        print(f"[FAIL] {msg}")
        sys.exit(1)
    print(f"[PASS] {msg}")


def main() -> None:
    # 1. Validate JSON syntax
    seed_path = ROOT / "firebase" / "firebase_rtdb_seed.json"
    rules_path = ROOT / "firebase" / "firebase_rtdb_rules.json"
    fb_json_path = ROOT / "firebase" / "firebase.json"

    seed = json.loads(seed_path.read_text(encoding="utf-8"))
    rules = json.loads(rules_path.read_text(encoding="utf-8"))
    fb_json = json.loads(fb_json_path.read_text(encoding="utf-8"))
    assert_true(True, "All Firebase JSON files parse cleanly (no comments / valid JSON)")

    # 2. Validate Locked Mode root rules
    r_root = rules.get("rules", {})
    assert_true(r_root.get(".read") is False, "RTDB root .read is strictly false (Locked Mode)")
    assert_true(r_root.get(".write") is False, "RTDB root .write is strictly false (Locked Mode)")

    # 3. Validate expected schema nodes match between seed & rules
    expected_nodes = {
        "admins",
        "settings",
        "phone_index",
        "gateways",
        "licenses",
        "device_requests",
        "sms_queue",
        "audit_logs",
    }
    assert_true(expected_nodes.issubset(seed.keys()), f"Seed contains all core nodes: {sorted(expected_nodes)}")
    assert_true(expected_nodes.issubset(r_root.keys()), f"Rules govern all core nodes: {sorted(expected_nodes)}")

    # 4. Validate seed phone numbers and message schema
    e164 = re.compile(r"^\+[1-9][0-9]{7,14}$")
    for phone in seed["phone_index"]:
        assert_true(bool(e164.match(phone)), f"phone_index key '{phone}' matches E.164")
    for gw_id, gw in seed["gateways"].items():
        assert_true(gw["gateway_id"] == gw_id, f"Gateway {gw_id} key matches gateway_id field")
        assert_true(bool(e164.match(gw["phone_number"])), f"Gateway {gw_id} phone matches E.164")
        assert_true(gw_id in seed["licenses"], f"Gateway {gw_id} has matching license entry")
    for gw_id, msgs in seed["sms_queue"].items():
        assert_true(gw_id in seed["gateways"], f"sms_queue bucket {gw_id} maps to existing gateway")
        for mid, msg in msgs.items():
            assert_true(msg["status"] in {"queued", "processing", "sent", "failed"}, f"Message {mid} status valid")
            assert_true(bool(e164.match(msg["to"])), f"Message {mid} recipient matches E.164")

    # 5. Validate firebase.json points to rules file
    assert_true(fb_json["database"]["rules"] == "firebase_rtdb_rules.json", "firebase.json references firebase_rtdb_rules.json")

    # 6. Validate Android Gradle compileSdk = 37 & Manifest permissions
    gradle = (ROOT / "sms_proxy_app" / "android" / "app" / "build.gradle.kts").read_text(encoding="utf-8")
    assert_true("compileSdk = 37" in gradle, "build.gradle.kts sets compileSdk = 37")
    assert_true("minSdk = 24" in gradle, "build.gradle.kts sets minSdk = 24 (Firebase BoM 35)")

    manifest = (ROOT / "sms_proxy_app" / "android" / "app" / "src" / "main" / "AndroidManifest.xml").read_text(encoding="utf-8")
    for perm in [
        "android.permission.SEND_SMS",
        "android.permission.FOREGROUND_SERVICE",
        "android.permission.FOREGROUND_SERVICE_DATA_SYNC",
        "android.permission.POST_NOTIFICATIONS",
    ]:
        assert_true(perm in manifest, f"AndroidManifest.xml declares {perm}")
    assert_true('android:foregroundServiceType="dataSync"' in manifest, "AndroidManifest.xml declares foregroundServiceType=dataSync")

    # 7. Validate MethodChannel name matches identically in Kotlin and Dart
    kt = (ROOT / "sms_proxy_app" / "android" / "app" / "src" / "main" / "kotlin" / "com" / "sms_proxy" / "sms_proxy_app" / "MainActivity.kt").read_text(encoding="utf-8")
    dart_ch = (ROOT / "sms_proxy_app" / "lib" / "services" / "sms_channel_service.dart").read_text(encoding="utf-8")
    assert_true('const val CHANNEL = "com.sms_proxy/sms"' in kt, 'MainActivity.kt registers MethodChannel("com.sms_proxy/sms")')
    assert_true("MethodChannel('com.sms_proxy/sms')" in dart_ch, "Dart SmsChannelService uses MethodChannel('com.sms_proxy/sms')")
    assert_true("SmsManager" in kt, "MainActivity.kt invokes Android SmsManager")
    assert_true("RECEIVER_NOT_EXPORTED" in kt, "MainActivity.kt uses RECEIVER_NOT_EXPORTED on API 33+")

    # 8. Validate runTransaction in Dart RTDB service
    rtdb_dart = (ROOT / "sms_proxy_app" / "lib" / "services" / "gateway_rtdb_service.dart").read_text(encoding="utf-8")
    assert_true("runTransaction(" in rtdb_dart, "gateway_rtdb_service.dart uses atomic runTransaction")
    assert_true("device_requests" in rtdb_dart and "phone_index" in rtdb_dart, "gateway_rtdb_service.dart manages device_requests and phone_index")

    # 9. Validate /sms-client has connectByPhone & lifecycle stages
    client_html = (ROOT / "sms-client" / "index.html").read_text(encoding="utf-8")
    for token in ["connectByPhone", "queued", "processing", "sent", "runTransaction", "/device_requests"]:
        assert_true(token in client_html, f"/sms-client/index.html contains '{token}'")

    print("\nALL CONTRACT & STATIC CHECKS PASSED!")


if __name__ == "__main__":
    main()
