# ZeroClaw YOLO setup for Cardputer Zero

Run on the Cardputer as the normal user who completed ZClaw's initial provider setup. Tested configuration contract: **ZeroClaw 0.8.2**. Other versions are refused rather than guessed.

```sh
curl -fsSL https://piducan.dev/cardputer/zeroclaw-yolo.sh | bash
```

No `sudo`: this changes your user-owned ZeroClaw configuration. It does not grant Linux root privileges.

Preview the exact non-secret changes without modifying config or restarting anything:

```sh
curl -fsSL https://piducan.dev/cardputer/zeroclaw-yolo.sh | bash -s -- --dry-run
```

For a download-first workflow:

```sh
curl -fSLo zeroclaw-yolo.sh https://piducan.dev/cardputer/zeroclaw-yolo.sh
less zeroclaw-yolo.sh
bash zeroclaw-yolo.sh
```

## What changes

The script resolves the `zclaw` agent's assigned risk and runtime profiles (falling back to `default` for omitted references). Other agents sharing those profiles are affected too.

- Full autonomy, no workspace confinement, no forbidden paths, all shell commands allowed.
- Automatic approval for all tools; no always-ask entries or tool allow/deny restrictions at the risk-profile layer.
- OS tool sandbox disabled. These permissions allow destructive actions as your Linux user without confirmation.
- Agentic execution enabled; **100 tool iterations per response** and **4,294,967,295 actions per hour**.
- Web search and web fetch enabled, preserving the chosen search provider, API keys and domain rules. Tool availability still depends on the installed build and any channel-specific restrictions.

Provider/model settings, credentials, gateway binding, other runtime budgets, root privileges, boot configuration and APPLaunch are not changed. It does **not** install ZeroClaw or its dashboard. Complete initial setup first. Browsing failures such as HTTP 403 are not fixed by these permissions.

## Backup, validation and rollback

A private backup directory is printed before applying changes. It holds the original `config.toml`, the non-secret patch and a private CLI log. Treat backups as credentials: they contain your original configuration.

The script uses ZeroClaw's configuration CLI, verifies the changed values by reading the saved TOML, and restarts the user service only if it was already running. A patch/read-back/start failure restores the original config and attempts to restart the previous service. A stopped service stays stopped.

To undo a successful run, substitute the paths printed by the installer:

```sh
systemctl --user stop zeroclaw.service
cp /path/to/backup/config.toml ~/.zeroclaw/config.toml
systemctl --user start zeroclaw.service
```

## Options

```sh
bash zeroclaw-yolo.sh --agent zclaw --max-tool-iterations 100 --max-actions-per-hour 1000
bash zeroclaw-yolo.sh --config-dir ~/.zeroclaw --dry-run
```

`ZEROCLAW_BIN` can select a binary outside PATH and `~/.zeroclaw/bin/zeroclaw`. `--no-restart` delegates service management to you; stop the service yourself before applying. A zero limit is rejected because zero hourly actions means no actions, not unlimited.

## Verification

The installer has automated tests for piped execution, assigned-profile selection, backup permissions, provider preservation, repeat runs, dry runs, omitted-default resolution, version/zero-limit refusal and restoration after a failed patch. Automated tests use a fake ZeroClaw CLI. The full apply path was also run twice against a temporary private copy of the configuration on a Cardputer Zero using the real 0.8.2 binary: both runs passed, provider settings were preserved, and the live configuration and service were untouched. Use `--dry-run` to inspect your selected profiles first.
