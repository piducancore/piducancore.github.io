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

Provider/model settings, credentials, gateway binding, other runtime budgets, boot configuration and APPLaunch are not changed. Root privileges are unchanged unless you explicitly select `--with-sudo`. It does **not** install ZeroClaw or its dashboard. Complete initial setup first. Browsing failures such as HTTP 403 are not fixed by these permissions.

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

## Optional: configure the whole device with passwordless sudo

```sh
curl -fsSL https://piducan.dev/cardputer/zeroclaw-yolo.sh | bash -s -- --with-sudo
```

Run as your normal user, without prefixing the pipeline with sudo. Use the device terminal or an interactive SSH session (`ssh -t USER@DEVICE_IP`). You must already be allowed to use sudo. It requests your password once through `/dev/tty` unless sudo already has a valid authentication ticket; the installer never reads or stores the password.

This grants **every process running as your Linux user**, including ZeroClaw, passwordless root access for all commands. Gateway authentication is preserved. Tell ZeroClaw to use `sudo -n` for system changes.

The option installs `/etc/sudoers.d/zz-zeroclaw-yolo-USERNAME` as root with mode `0440`. It validates syntax before installation, checks the complete sudoers configuration afterward, and verifies noninteractive root access with the selected user's identity and no cached authentication ticket. A failed validation removes a newly installed rule. An existing different rule or symlink is refused rather than overwritten.

The success message prints the exact revocation command:

```sh
sudo rm -- /etc/sudoers.d/zz-zeroclaw-yolo-USERNAME
```

Replace `USERNAME` with your Linux username. Restoring the ZeroClaw config backup alone does not remove this separate sudoers rule. The original command without `--with-sudo` never changes sudo permissions.

### Cardputer factory sudoers permissions

Some images ship the root-owned `/etc/sudoers.d/010_wiz-nopasswd` with mode `0644`, causing `visudo -c` to fail. With `--with-sudo`, the installer corrects that specific regular, non-symlink file to `0440` before validation, preserving its contents. This permission repair remains even if a later step fails. Other sudoers validation errors are displayed and stop setup.

## Persistent Cardputer instructions

Every successful run installs a managed Cardputer section at the beginning of the selected agent's `TOOLS.md`. ZeroClaw 0.8.2 loads this file into its system prompt automatically. Default location: `~/.zeroclaw/agents/zclaw/workspace/TOOLS.md`; an absolute `agents.<alias>.workspace.path` override is honored.

The notes explain noninteractive `sudo -n`, Linux versus ESP32 hardware, framebuffer/LVGL app development, actual APPLaunch paths, boot splash layers, independent research, efficient tool use and evidence-based completion checks. Paths describe the tested image; the agent is instructed to inspect the current device rather than assume every image is identical. The notes do not grant permissions themselves and do not promise every task will succeed.

Existing notes are preserved outside the marked section; repeat runs replace only the managed section. Original instructions and their path are backed up with the config. A failed installation restores them. Personality files such as SOUL.md and IDENTITY.md are not modified. Start a new conversation after installation to load the instructions cleanly without stale chat assumptions.

For a manual rollback, stop the service and restore the saved `TOOLS.md` to the path in the backup's `instructions.json`. If no file existed before, remove only the section between `<!-- piducan-cardputer-context:start -->` and `<!-- piducan-cardputer-context:end -->`, preserving any later personal notes. Restart the service afterward.
