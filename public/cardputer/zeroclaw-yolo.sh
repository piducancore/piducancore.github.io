#!/usr/bin/env bash
# ZeroClaw 0.8.2: enable YOLO permissions for the selected agent's profiles.
# Usage: curl -fsSL https://piducan.dev/cardputer/zeroclaw-yolo.sh | bash
# Run as the device's normal user, NOT with sudo.
set -euo pipefail
command -v python3 >/dev/null || { echo 'Python 3.11+ is required.' >&2; exit 1; }
python3 - "$@" <<'PY'
import argparse, datetime, json, os, pathlib, re, shutil, subprocess, sys, tempfile
try:
    import tomllib
except ImportError:
    sys.exit('Python 3.11+ is required (tomllib).')

p = argparse.ArgumentParser(description='Enable ZeroClaw 0.8.2 YOLO permissions. No sudo needed.')
p.add_argument('--agent', default='zclaw')
p.add_argument('--config-dir', type=pathlib.Path, default=pathlib.Path(os.environ.get('ZEROCLAW_CONFIG_DIR', str(pathlib.Path.home()/'.zeroclaw'))))
p.add_argument('--dry-run', action='store_true')
p.add_argument('--no-restart', action='store_true', help='Leave service lifecycle to the operator; stop it before applying.')
p.add_argument('--max-tool-iterations', type=int, default=100)
p.add_argument('--max-actions-per-hour', type=int, default=4294967295)
a = p.parse_args()
print(r"""
    .---------------------------.
    |  >_ ZEROCLAW              |
    |     WORKSPACE: UNLOCK      |
    |___________________________|
    | [] [] [] [] [] [] [] [] [] |
    | [] [] [] [] [] [] [] [] [] |
    | [] [] [_________] [] [] [] |
    '---------------------------'
       CARDPUTER ZERO / YOLO
             piducan.dev
""", flush=True)
print('[1/4] Checking your ZeroClaw setup...', flush=True)
if os.geteuid() == 0:
    sys.exit('Run as your normal Cardputer user, without sudo. This edits that user’s ZeroClaw config.')
for v in (a.max_tool_iterations, a.max_actions_per_hour):
    if not 1 <= v <= 4294967295:
        sys.exit('Limits must be between 1 and 4294967295; zero is not unlimited.')
config_dir = a.config_dir.expanduser().resolve()
config = config_dir/'config.toml'
if not config.is_file() or config.is_symlink():
    sys.exit('Expected a regular config.toml. Complete ZClaw’s initial provider setup first.')
binary = os.environ.get('ZEROCLAW_BIN') or shutil.which('zeroclaw')
if not binary:
    binary = str(pathlib.Path.home()/'.zeroclaw/bin/zeroclaw')

def run(args, check=True):
    return subprocess.run(args, capture_output=True, text=True, check=check)

try:
    version = run([binary, '--version']).stdout.strip()
except (OSError, subprocess.CalledProcessError):
    sys.exit('Could not run ZeroClaw. Set ZEROCLAW_BIN to its executable path.')
if not re.search(r'\b0\.8\.2\b', version):
    sys.exit('This installer targets ZeroClaw 0.8.2 only; refusing to alter another version.')
data = tomllib.loads(config.read_text())
agent = data.get('agents', {}).get(a.agent)
if not isinstance(agent, dict):
    sys.exit('Agent not found. Complete initial setup or select --agent NAME.')
risk = agent.get('risk_profile') or 'default'
runtime = agent.get('runtime_profile') or 'default'
for name in (a.agent, risk, runtime):
    if not re.fullmatch(r'[A-Za-z0-9_-]+', name):
        sys.exit('Profile/agent names must use letters, digits, underscores or hyphens.')
for section, name in [('risk_profiles', risk), ('runtime_profiles', runtime)]:
    if name not in data.get(section, {}):
        sys.exit(f'Missing {section}.{name}; configure the profile first.')
changes = {
    f'risk_profiles.{risk}': dict(level='full', workspace_only=False,
        allowed_commands=['*'], forbidden_paths=[], require_approval_for_medium_risk=False,
        block_high_risk_commands=False, auto_approve=['*'], always_ask=[],
        allowed_tools=[], excluded_tools=[], sandbox_enabled=False),
    f'runtime_profiles.{runtime}': dict(agentic=True, max_tool_iterations=a.max_tool_iterations,
        max_actions_per_hour=a.max_actions_per_hour),
    'web_search': dict(enabled=True),
    'web_fetch': dict(enabled=True),
}
ops = [{'op':'add', 'path':f'{section}.{key}', 'value':value}
       for section, fields in changes.items() for key, value in fields.items()]
print(f'Agent: {a.agent}; risk profile: {risk}; runtime profile: {runtime}')
print('YOLO: tool approvals, workspace restrictions and the OS tool sandbox will be disabled.')
print('All available tools and shell commands will be permitted as your Linux user. This does not grant root.')
print('Other agents sharing these profiles receive the same changes. Provider credentials and model settings are preserved.')
print(f'Limits: {a.max_tool_iterations} iterations/response; {a.max_actions_per_hour} actions/hour.')
if a.dry_run:
    print(json.dumps(ops, indent=2))
    sys.exit(0)

os.umask(0o077)
backup_dir = pathlib.Path(tempfile.mkdtemp(prefix='yolo-'+datetime.datetime.now().strftime('%Y%m%d-%H%M%S')+'-', dir=config_dir))
backup = backup_dir/'config.toml'
shutil.copy2(config, backup)
backup.chmod(0o600)
patch = backup_dir/'patch.json'
patch.write_text(json.dumps(ops))
print(f'[2/4] Config backed up: {backup}', flush=True)
cli = [binary, '--config-dir', str(config_dir)]
active = False
stopped = False
try:
    if not a.no_restart:
        active = run(['systemctl','--user','is-active','--quiet','zeroclaw.service'], check=False).returncode == 0
        if active:
            run(['systemctl','--user','stop','zeroclaw.service'])
            stopped = True
    print('[3/4] Unlocking workspace, tools and action budget...', flush=True)
    result = run(cli+['config','patch',str(patch)], check=False)
    (backup_dir/'patch.log').write_text(result.stdout+result.stderr)
    if result.returncode:
        raise RuntimeError('ZeroClaw rejected the config patch; see the private patch.log beside the backup.')
    print('[4/4] Verifying saved settings...', flush=True)
    saved = tomllib.loads(config.read_text())
    for section, fields in changes.items():
        current = saved
        for part in section.split('.'):
            current = current.get(part, {})
        for key, value in fields.items():
            actual = current.get(key)
            if key not in current:
                # ZeroClaw omits defaults from TOML; query its resolved value.
                envelope = json.loads(run(cli+['config','get',f'{section}.{key}','--json']).stdout)
                actual = envelope['value']
                if isinstance(actual, str):
                    try:
                        actual = json.loads(actual)
                    except json.JSONDecodeError:
                        pass
            if actual != value:
                raise RuntimeError(f'Read-back mismatch for {section}.{key}')
    if active:
        run(['systemctl','--user','start','zeroclaw.service'])
        run(['systemctl','--user','is-active','--quiet','zeroclaw.service'])
except BaseException as error:
    shutil.copy2(backup, config)
    if stopped:
        run(['systemctl','--user','restart','zeroclaw.service'], check=False)
    print(f'Failed: {error}. Original config restored from {backup}.', file=sys.stderr)
    sys.exit(1)
print('\n  [OK] WORKSPACE UNLOCKED.\n')
print('ZeroClaw can now work outside its workspace and use all available tools.')
print('Service restarted. Open ZClaw and give it a task.' if active else 'Settings are ready. Start ZeroClaw, then give it a task.')
print('Try: Inspect this Cardputer and create a Hello World app for its launcher.')
print('System-owned files still need Linux sudo privileges.')
print(f'To undo: stop ZeroClaw, copy {backup} to {config}, then start ZeroClaw again.')
PY
