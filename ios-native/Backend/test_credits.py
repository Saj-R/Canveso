import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from credits import Credits
class CreditTests(unittest.TestCase):
 def setUp(self):
  self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup);self.ledger=Credits(Path(self.tmp.name)/'credits.db')
 def test_idempotent_grants(self):
  self.ledger.grant('week1','user',5,100);self.ledger.grant('week1','user',5,100)
  self.assertEqual(self.ledger.balance('user',now=0),5)
 def test_reservation_and_refund_once(self):
  c=self.ledger;c.grant('topup','user',3)
  self.assertEqual(c.reserve('job','user',now=1),'created');self.assertEqual(c.reserve('job','user',now=1),'reserved')
  self.assertEqual(c.balance('user',now=1),2)
  c.finish('job','user',False,now=2);c.finish('job','user',False,now=2)
  self.assertEqual(c.balance('user',now=2),3)
 def test_expiry_does_not_refund_new_week(self):
  c=self.ledger;c.grant('week1','user',1,100);c.reserve('job','user',now=99);c.grant('week2','user',1,200)
  c.finish('job','user',False,now=101);self.assertEqual(c.balance('user',now=101),1)
 def test_concurrent_reservations_cannot_overspend(self):
  c=self.ledger;c.grant('topup','user',1)
  def reserve(i):
   try:return c.reserve(str(i),'user')
   except ValueError:return 'declined'
  with ThreadPoolExecutor(max_workers=4) as pool: results=list(pool.map(reserve,range(4)))
  self.assertEqual(results.count('created'),1);self.assertEqual(c.balance('user'),0)
 def test_other_user_cannot_finish(self):
  c=self.ledger;c.grant('topup','user',1);c.reserve('job','user')
  with self.assertRaises(ValueError):c.finish('job','other',False)
 def test_success_is_final(self):
  c=self.ledger;c.grant('topup','user',1);c.reserve('job','user');c.finish('job','user',True)
  with self.assertRaises(ValueError):c.finish('job','user',False)
  self.assertEqual(c.balance('user'),0)
if __name__=='__main__':unittest.main()
