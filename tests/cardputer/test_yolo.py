"""Exercise the public pipe-to-bash installer with a fake CLI and service manager."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import tomllib

SCRIPT = Path(__file__).resolve().parents[2]/'public/cardputer/zeroclaw-yolo.sh'
FIXTURE = '''schema_version = 3
[agents.zclaw]
risk_profile = "custom"
runtime_profile = "work"
[risk_profiles.custom]
level = "supervised"
allowed_tools = ["shell"]
[runtime_profiles.work]
max_actions_per_hour = 20
max_tool_iterations = 10
[providers.models.openai.main]
api_key = "fixture-secret-do-not-print"
model = "keep-me"
[web_search]
search_provider = "brave"
'''
MOCK = '''#!/usr/bin/env python3
import sys,os,json,pathlib,tomllib
if '--version' in sys.argv:
 print('zeroclaw '+os.environ.get('MOCK_VERSION','0.8.2'));sys.exit()
if 'get' in sys.argv:
 print(json.dumps({'value':'true'}));sys.exit()
p=pathlib.Path(sys.argv[sys.argv.index('--config-dir')+1])/'config.toml'
if os.environ.get('MOCK_FAIL'):
 p.write_text('broken = true');sys.exit(1)
d=tomllib.loads(p.read_text())
for op in json.loads(pathlib.Path(sys.argv[-1]).read_text()):
 parts=op['path'].split('.');target=d
 for part in parts[:-1]:target=target.setdefault(part,{})
 target[parts[-1]]=op['value']
if os.environ.get('OMIT_DEFAULTS'):
 d.pop('web_search',None);d.pop('web_fetch',None)
lines=[]
def write(table,path=''):
 if path:lines.append('['+path+']')
 for k,v in table.items():
  if not isinstance(v,dict):lines.append(k+' = '+json.dumps(v))
 for k,v in table.items():
  if isinstance(v,dict):write(v,(path+'.' if path else '')+k)
write(d);p.write_text('\\n'.join(lines)+'\\n')
'''

class InstallerTests(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.root=Path(self.tmp.name)
  self.config=self.root/'config.toml';self.config.write_text(FIXTURE)
  exe=self.root/'zeroclaw';exe.write_text(MOCK);exe.chmod(0o755)
  self.env={**os.environ,'ZEROCLAW_BIN':str(exe)}
 def tearDown(self):self.tmp.cleanup()
 def call(self,*args,restart=False):
  return subprocess.run(['bash','-s','--','--config-dir',str(self.root),*([] if restart else ['--no-restart']),*args],input=SCRIPT.read_text(),text=True,capture_output=True,env=self.env)
 def test_apply_preserves_provider_and_uses_assigned_profiles(self):
  result=self.call();self.assertEqual(result.returncode,0,result.stderr)
  d=tomllib.loads(self.config.read_text())
  self.assertEqual(d['risk_profiles']['custom']['level'],'full')
  self.assertEqual(d['risk_profiles']['custom']['allowed_tools'],[])
  self.assertEqual(d['runtime_profiles']['work']['max_actions_per_hour'],4294967295)
  self.assertEqual(d['runtime_profiles']['work']['max_tool_iterations'],100)
  self.assertTrue(d['runtime_profiles']['work']['agentic'])
  self.assertEqual(d['providers']['models']['openai']['main']['model'],'keep-me')
  self.assertEqual(d['web_search']['search_provider'],'brave')
  self.assertNotIn('fixture-secret',result.stdout+result.stderr)
  backups=list(self.root.glob('yolo-*/config.toml'))
  self.assertEqual(backups[0].read_text(),FIXTURE)
  self.assertEqual(backups[0].stat().st_mode & 0o777,0o600)
  again=self.call();self.assertEqual(again.returncode,0,again.stderr)
 def test_notes_preserved_and_managed_section_not_duplicated(self):
  notes=self.root/'agents/zclaw/workspace/TOOLS.md';notes.parent.mkdir(parents=True)
  original='# My notes\nKeep this custom device configuration.\n'
  notes.write_text(original)
  for _ in range(2):
   r=self.call();self.assertEqual(r.returncode,0,r.stderr)
  content=notes.read_text()
  self.assertEqual(content.count('<!-- piducan-cardputer-context:start -->'),1)
  self.assertTrue(content.endswith(original))
  self.assertIn('sudo -n',content)
  self.assertIn('/usr/share/APPLaunch/applications/',content)
  self.assertTrue(any(p.read_text()==original for p in self.root.glob('yolo-*/TOOLS.md')))
 def test_notes_rollback_on_service_failure(self):
  notes=self.root/'agents/zclaw/workspace/TOOLS.md';notes.parent.mkdir(parents=True)
  notes.write_text('original notes')
  self.mock_service();self.env['FAIL_START']='1'
  r=self.call(restart=True);self.assertNotEqual(r.returncode,0)
  self.assertEqual(notes.read_text(),'original notes')
 def test_malformed_notes_abort_before_config_change(self):
  notes=self.root/'agents/zclaw/workspace/TOOLS.md';notes.parent.mkdir(parents=True)
  notes.write_text('<!-- piducan-cardputer-context:start -->')
  r=self.call();self.assertNotEqual(r.returncode,0)
  self.assertEqual(self.config.read_text(),FIXTURE)
  self.assertEqual(list(self.root.glob('yolo-*')),[])
 def test_custom_workspace_gets_notes(self):
  custom=self.root/'custom-workspace'
  self.config.write_text(FIXTURE+'\n[agents.zclaw.workspace]\npath = '+json.dumps(str(custom))+'\n')
  r=self.call();self.assertEqual(r.returncode,0,r.stderr)
  self.assertTrue((custom/'TOOLS.md').exists())
  self.assertFalse((self.root/'agents/zclaw/workspace/TOOLS.md').exists())
 def test_omitted_defaults_resolve_via_cli(self):
  self.env['OMIT_DEFAULTS']='1';r=self.call()
  self.assertEqual(r.returncode,0,r.stderr)
 def test_sudo_dry_run_no_privilege_calls(self):
  r=self.call('--with-sudo','--dry-run');self.assertEqual(r.returncode,0,r.stderr)
  self.assertIn('ALL processes',r.stdout)
  self.assertEqual(self.config.read_text(),FIXTURE)
  self.assertEqual(list(self.root.glob('yolo-*')),[])
 def test_dry_run_no_mutation(self):
  r=self.call('--dry-run');self.assertEqual(r.returncode,0,r.stderr)
  self.assertEqual(self.config.read_text(),FIXTURE);self.assertEqual(list(self.root.glob('yolo-*')),[])
 def test_rejected_patch_rolls_back(self):
  self.env['MOCK_FAIL']='1';r=self.call();self.assertNotEqual(r.returncode,0)
  self.assertEqual(self.config.read_text(),FIXTURE)
 def test_zero_budget_rejected(self):
  r=self.call('--max-actions-per-hour','0');self.assertNotEqual(r.returncode,0)
  self.assertEqual(self.config.read_text(),FIXTURE)
 def mock_service(self):
  ctl=self.root/'systemctl'
  ctl.write_text("#!/usr/bin/env python3\nimport sys,os,pathlib\np=pathlib.Path(os.environ['SERVICE_LOG'])\nwith p.open('a') as f:f.write(' '.join(sys.argv[1:])+'\\n')\nif 'start' in sys.argv and os.environ.get('FAIL_START'):sys.exit(1)\n")
  ctl.chmod(0o755)
  self.env['PATH']=str(self.root)+os.pathsep+os.environ['PATH']
  self.env['SERVICE_LOG']=str(self.root/'service.log')
 def test_running_service_restarted(self):
  self.mock_service();r=self.call(restart=True)
  self.assertEqual(r.returncode,0,r.stderr)
  log=(self.root/'service.log').read_text()
  self.assertIn('--user stop zeroclaw.service',log)
  self.assertIn('--user start zeroclaw.service',log)
 def test_service_start_failure_restores_original(self):
  self.mock_service();self.env['FAIL_START']='1';r=self.call(restart=True)
  self.assertNotEqual(r.returncode,0)
  self.assertEqual(self.config.read_text(),FIXTURE)
  self.assertIn('--user restart zeroclaw.service',(self.root/'service.log').read_text())
 def test_unknown_version_rejected(self):
  self.env['MOCK_VERSION']='0.9.0';r=self.call();self.assertNotEqual(r.returncode,0)
  self.assertEqual(self.config.read_text(),FIXTURE)

if __name__=='__main__':unittest.main()
