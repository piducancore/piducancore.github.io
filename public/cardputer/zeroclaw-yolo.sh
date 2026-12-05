#!/usr/bin/env bash
# ZeroClaw 0.8.2: enable YOLO permissions for the selected agent's profiles.
# Usage: curl -fsSL https://piducan.dev/cardputer/zeroclaw-yolo.sh | bash
# Run as the device's normal user, NOT with sudo.
set -euo pipefail
command -v python3 >/dev/null || { echo 'Python 3.11+ is required.' >&2; exit 1; }
python3 - "$@" <<'PY'
import argparse, datetime, json, os, pathlib, pwd, re, shutil, subprocess, sys, tempfile
try:
    import tomllib
except ImportError:
    sys.exit('Python 3.11+ is required (tomllib).')


# Runs under sudo; no downloaded helpers, shell interpolation, or user-owned root scripts.
SUDO_HELPER = r"""
import os, pathlib, pwd, re, subprocess, sys, tempfile

def install_rule(username, directory=pathlib.Path('/etc/sudoers.d')):
    if not re.fullmatch(r'[a-z_][a-z0-9_-]*', username):
        raise RuntimeError('Unsupported Linux username')
    if pwd.getpwnam(username).pw_uid == 0:
        raise RuntimeError('Refusing a rule for root')
    visudo = '/usr/sbin/visudo'
    if not directory.is_dir() or directory.is_symlink():
        raise RuntimeError('Expected a real /etc/sudoers.d directory')
    # Some Cardputer images ship this root-owned rule as 0644.
    # Correct only that known file; never rewrite its contents.
    factory = directory/'010_wiz-nopasswd'
    if factory.exists() and not factory.is_symlink() and factory.is_file():
        info = factory.stat()
        if info.st_uid == 0 and info.st_mode & 0o777 == 0o644:
            factory.chmod(0o440)
            print('Repaired factory sudoers permissions: 010_wiz-nopasswd (0644 -> 0440)', flush=True)
    subprocess.run([visudo, '-c'], check=True, capture_output=True)
    target = directory/('zz-zeroclaw-yolo-' + username)
    payload = '# Managed by piducan.dev/cardputer/zeroclaw-yolo.sh\n' + username + ' ALL=(ALL:ALL) NOPASSWD: ALL\n'
    if target.is_symlink():
        raise RuntimeError('Refusing a symlink sudoers rule')
    existed = target.exists()
    if existed and (target.read_text() != payload or target.stat().st_uid != 0 or target.stat().st_mode & 0o777 != 0o440):
        raise RuntimeError('Existing sudoers rule differs; refusing to overwrite it')
    fd, name = tempfile.mkstemp(prefix='.zeroclaw-', dir=directory)
    temporary = pathlib.Path(name)
    installed = False
    try:
        with os.fdopen(fd, 'w') as f:
            f.write(payload)
            f.flush()
            os.fsync(f.fileno())
        os.chown(temporary, 0, 0)
        temporary.chmod(0o440)
        subprocess.run([visudo, '-cf', str(temporary)], check=True, capture_output=True)
        if not existed:
            os.replace(temporary, target)
            installed = True
        subprocess.run([visudo, '-c'], check=True, capture_output=True)
        # Check actual noninteractive root access in the user's context, with no cached ticket.
        result = subprocess.run(['/usr/sbin/runuser', '-u', username, '--', '/usr/bin/sudo', '-k', '-n', '/usr/bin/id', '-u'], check=True, capture_output=True, text=True)
        if result.stdout.strip() != '0':
            raise RuntimeError('Passwordless root verification failed')
    except BaseException:
        if installed:
            target.unlink()
        raise
    finally:
        temporary.unlink(missing_ok=True)
    print('Verified passwordless sudo: ' + str(target))

if __name__ == '__main__':
    try:
        install_rule(sys.argv[1])
    except subprocess.CalledProcessError as error:
        print('Privileged check failed: ' + ' '.join(error.cmd), file=sys.stderr)
        for output in (error.stdout, error.stderr):
            if output:
                print(output.decode(errors='replace') if isinstance(output, bytes) else output, file=sys.stderr)
        sys.exit(1)
"""

p = argparse.ArgumentParser(description='Enable ZeroClaw 0.8.2 YOLO permissions. No sudo needed.')
p.add_argument('--agent', default='zclaw')
p.add_argument('--config-dir', type=pathlib.Path, default=pathlib.Path(os.environ.get('ZEROCLAW_CONFIG_DIR', str(pathlib.Path.home()/'.zeroclaw'))))
p.add_argument('--dry-run', action='store_true')
p.add_argument('--with-sudo', action='store_true', help='Grant this Linux user passwordless sudo for all commands (asks for your password once).')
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
print('All available tools and shell commands will be permitted as your Linux user.')
if not a.with_sudo:
    print('Root privileges are unchanged; use --with-sudo to enable passwordless administrator access.')
print('Other agents sharing these profiles receive the same changes. Provider credentials and model settings are preserved.')
print(f'Limits: {a.max_tool_iterations} iterations/response; {a.max_actions_per_hour} actions/hour.')
username = pwd.getpwuid(os.getuid()).pw_name
if a.with_sudo:
    if not re.fullmatch(r'[a-z_][a-z0-9_-]*', username):
        sys.exit('Unsupported Linux username for sudoers.')
    print(f'Passwordless sudo: {username} and ALL processes running as that user will gain root access.')
if a.dry_run:
    print(json.dumps(ops, indent=2))
    sys.exit(0)

if a.with_sudo:
    if sys.platform != 'linux':
        sys.exit('--with-sudo requires Linux.')
    try:
        with open('/dev/tty', 'r+b', buffering=0) as tty:
            subprocess.run(['/usr/bin/sudo', '-v'], stdin=tty, stdout=tty, stderr=tty, check=True)
    except (OSError, subprocess.CalledProcessError):
        sys.exit('Sudo authentication failed. Run from the Cardputer terminal or an interactive SSH session (ssh -t). No settings changed.')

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
    if a.with_sudo:
        print('[sudo] Installing and verifying passwordless administrator access...', flush=True)
        result = run(['/usr/bin/sudo', '-n', '/usr/bin/python3', '-c', SUDO_HELPER, username], check=False)
        (backup_dir/'sudo.log').write_text(result.stdout+result.stderr)
        if result.returncode:
            print(result.stderr.strip(), file=sys.stderr)
            raise RuntimeError('Sudo setup failed; any newly installed rule was removed. See private sudo.log.')
        print(result.stdout.strip(), flush=True)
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
if a.with_sudo:
    print('Administrator access ready. Tell ZeroClaw to use sudo -n for system changes.')
    print(f'To revoke: sudo rm -- /etc/sudoers.d/zz-zeroclaw-yolo-{username}')
else:
    print('System-owned files still need Linux sudo privileges.')
print(f'To undo: stop ZeroClaw, copy {backup} to {config}, then start ZeroClaw again.')
PY
