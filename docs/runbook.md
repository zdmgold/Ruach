# Runbook

How the project is checked, built and released. Nothing here contains a secret; secrets live only in GitHub repository secrets.

## Every change

1. Work on branch `ci-analyser`; push it. `check.yml` runs analysis, the literal-string and ARB-parity checks and all tests (including the balance report; read its `BALANCE` lines in the log).
2. Fix until green, then `git push origin ci-analyser:main`.
3. Log the decision in `docs/decisions.md` (a D-number and a status row).

## Test builds

- `build_and_deploy` (manual), input `fast`: release-mode APK signed with the debug key, with the result-screen stats line (`RUACH_TEST`). Artifact `ruach-fast-test-apk`. Not for the store.
- `build_and_deploy`, input `debug`: debug APK.
- `smoke_apk` (manual): installs the fast APK on an emulator, taps, and prints whether the app is still running.

## Store release (not done yet)

1. Generate the keystore (alias `Ruach`, owner `zdmgold`) and set the four Android signing secrets at the signing batch (p7b). Passwords are given in chat once and never written down. Keep a copy of the keystore outside GitHub; use Play App Signing.
2. R8 is on with keep rules (D-067). After adding any plugin, run `smoke_apk` before the store build.
3. Replace the Google test ad IDs with production IDs; put the publisher line in `website/app-ads.txt`; block sensitive ad categories in AdMob.

Bible packs: rebuild with `python3 tools/scripture/pack.py`, check with `python3 tools/scripture/verify.py`; the emulator walk-through is `three_d.yml` with `which=reader`; remote flag `readerDownloadEnabled` turns downloads off.
4. iOS: Codemagic build, Apple team ID and App Store Connect key.
5. Fill the store forms from `store_submission/` and check each answer on the day.
6. Name clearance search and the owner's decision on the audience (13+ with ads, or very young children) come first.

## Rotating access

The GitHub token used for the build was pasted into chat: revoke it when the build is finished and issue a new one for later work.
