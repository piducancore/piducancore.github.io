"""Test the root helper in a temporary directory without granting privileges."""
import ast
import os
import pathlib
import subprocess
import tempfile
import types
import unittest
from unittest.mock import patch

SCRIPT=pathlib.Path(__file__).resolve().parents[2]/'public/cardputer/zeroclaw-yolo.sh'
source=SCRIPT.read_text().split("<<'PY'\n",1)[1].rsplit('\nPY',1)[0]
module=ast.parse(source)
helper=next(ast.literal_eval(n.value) for n in module.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='SUDO_HELPER' for t in n.targets))
ns={'__name__':'test_helper'}
exec(helper,ns)

class SudoRuleTests(unittest.TestCase):
 def setUp(self):
  self.temp=tempfile.TemporaryDirectory();self.root=pathlib.Path(self.temp.name)
  self.target=self.root/'zz-zeroclaw-yolo-testuser'
  self.chown=patch.object(ns['os'],'chown').start()
  self.user=patch.object(ns['pwd'],'getpwnam',return_value=types.SimpleNamespace(pw_uid=1000)).start()
  self.run=patch.object(ns['subprocess'],'run',return_value=types.SimpleNamespace(stdout='0\n')).start()
 def tearDown(self):patch.stopall();self.temp.cleanup()
 def test_install_validates_and_checks_real_access(self):
  ns['install_rule']('testuser',self.root)
  self.assertIn('testuser ALL=(ALL:ALL) NOPASSWD: ALL',self.target.read_text())
  self.assertEqual(self.target.stat().st_mode&0o777,0o440)
  commands=[c.args[0] for c in self.run.call_args_list]
  self.assertEqual(commands[0],['/usr/sbin/visudo','-c'])
  self.assertEqual(commands[1][:2],['/usr/sbin/visudo','-cf'])
  self.assertEqual(commands[-1],['/usr/sbin/runuser','-u','testuser','--','/usr/bin/sudo','-k','-n','/usr/bin/id','-u'])
 def test_factory_permissions_repaired_without_content_changes(self):
  factory=self.root/'010_wiz-nopasswd';factory.write_text('factory rule');factory.chmod(0o644)
  original=pathlib.Path.stat
  def root_owned(path,*args,**kwargs):
   info=original(path,*args,**kwargs)
   if path==factory:
    values=list(info);values[4]=0;return os.stat_result(values)
   return info
  with patch.object(pathlib.Path,'stat',root_owned):ns['install_rule']('testuser',self.root)
  self.assertEqual(factory.stat().st_mode&0o777,0o440)
  self.assertEqual(factory.read_text(),'factory rule')
 def test_factory_symlink_untouched(self):
  original=self.root/'other';original.write_text('keep');original.chmod(0o644)
  (self.root/'010_wiz-nopasswd').symlink_to(original)
  ns['install_rule']('testuser',self.root)
  self.assertEqual(original.stat().st_mode&0o777,0o644)
 def test_failed_verification_removes_rule(self):
  self.run.side_effect=[types.SimpleNamespace(stdout=''),types.SimpleNamespace(stdout=''),types.SimpleNamespace(stdout=''),subprocess.CalledProcessError(1,'sudo')]
  with self.assertRaises(subprocess.CalledProcessError):ns['install_rule']('testuser',self.root)
  self.assertFalse(self.target.exists());self.assertEqual(list(self.root.iterdir()),[])
 def test_failed_syntax_never_installs(self):
  self.run.side_effect=[types.SimpleNamespace(stdout=''),subprocess.CalledProcessError(1,'visudo')]
  with self.assertRaises(subprocess.CalledProcessError):ns['install_rule']('testuser',self.root)
  self.assertEqual(list(self.root.iterdir()),[])
 def test_existing_different_rule_preserved(self):
  self.target.write_text('existing rule')
  with self.assertRaises(RuntimeError):ns['install_rule']('testuser',self.root)
  self.assertEqual(self.target.read_text(),'existing rule')
 def test_username_injection_rejected(self):
  with self.assertRaises(RuntimeError):ns['install_rule']('bad\nALL',self.root)
  self.run.assert_not_called()
 def test_symlink_refused(self):
  other=self.root/'other';other.write_text('keep');self.target.symlink_to(other)
  with self.assertRaises(RuntimeError):ns['install_rule']('testuser',self.root)
  self.assertEqual(other.read_text(),'keep')

if __name__=='__main__':unittest.main()
