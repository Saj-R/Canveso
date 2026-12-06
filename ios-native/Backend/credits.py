"""Transactional credit accounting; no StoreKit validation or scheduler is implied.
Only trusted server code may call grant after verifying an entitlement/transaction.
Expired weekly grants are never refunded into a new week. Top-ups can be nonexpiring.
"""
import json
import sqlite3
import time
from contextlib import contextmanager

class Credits:
    def __init__(self, path):
        self.path = str(path)
        with self.connection() as db:
            db.executescript('''
                CREATE TABLE IF NOT EXISTS grants (
                    id TEXT PRIMARY KEY, user_id TEXT NOT NULL,
                    amount INTEGER NOT NULL CHECK(amount>0),
                    remaining INTEGER NOT NULL CHECK(remaining>=0), expires INTEGER
                );
                CREATE TABLE IF NOT EXISTS jobs (
                    id TEXT PRIMARY KEY, user_id TEXT NOT NULL, state TEXT NOT NULL,
                    allocation TEXT NOT NULL
                );
            ''')
    @contextmanager
    def connection(self):
        db = sqlite3.connect(self.path, timeout=10, isolation_level=None)
        try:
            yield db
        finally:
            db.close()
    @contextmanager
    def transaction(self):
        with self.connection() as db:
            db.execute('BEGIN IMMEDIATE')
            try:
                yield db
                db.execute('COMMIT')
            except BaseException:
                db.execute('ROLLBACK')
                raise
    def grant(self, grant_id, user_id, amount, expires=None):
        if type(amount) is not int or amount <= 0:
            raise ValueError('amount must be positive')
        with self.transaction() as db:
            old = db.execute('SELECT user_id,amount,expires FROM grants WHERE id=?',(grant_id,)).fetchone()
            if old:
                if old != (user_id,amount,expires): raise ValueError('grant id already used with different parameters')
                return
            db.execute('INSERT INTO grants VALUES (?,?,?,?,?)',(grant_id,user_id,amount,amount,expires))
    def balance(self, user_id, now=None):
        now = int(time.time()) if now is None else now
        with self.connection() as db:
            return db.execute('SELECT coalesce(sum(remaining),0) FROM grants WHERE user_id=? AND (expires IS NULL OR expires>?)',(user_id,now)).fetchone()[0]
    def reserve(self, job_id, user_id, amount=1, now=None):
        if type(amount) is not int or amount<=0: raise ValueError('amount must be positive')
        now = int(time.time()) if now is None else now
        with self.transaction() as db:
            old = db.execute('SELECT user_id,state,allocation FROM jobs WHERE id=?',(job_id,)).fetchone()
            if old:
                if old[0] != user_id or sum(n for _,n in json.loads(old[2])) != amount: raise ValueError('job id conflict')
                return old[1]  # caller must not launch a second provider request
            grants=db.execute('SELECT id,remaining FROM grants WHERE user_id=? AND remaining>0 AND (expires IS NULL OR expires>?) ORDER BY expires IS NULL,expires,id',(user_id,now)).fetchall()
            if sum(n for _,n in grants)<amount: raise ValueError('insufficient credits')
            needed=amount; allocation=[]
            for grant_id,remaining in grants:
                take=min(remaining,needed)
                if take:
                    db.execute('UPDATE grants SET remaining=remaining-? WHERE id=?',(take,grant_id));allocation.append((grant_id,take));needed-=take
                if not needed: break
            db.execute('INSERT INTO jobs VALUES (?,?,?,?)',(job_id,user_id,'reserved',json.dumps(allocation)))
            return 'created'
    def finish(self, job_id, user_id, success, now=None):
        now = int(time.time()) if now is None else now
        if type(success) is not bool: raise ValueError('success must be boolean')
        with self.transaction() as db:
            old=db.execute('SELECT user_id,state,allocation FROM jobs WHERE id=?',(job_id,)).fetchone()
            if not old or old[0]!=user_id: raise ValueError('unknown job')
            state='completed' if success else 'failed'
            if old[1] != 'reserved':
                if old[1]!=state: raise ValueError('conflicting completion')
                return
            if not success:
                for grant_id,amount in json.loads(old[2]):
                    db.execute('UPDATE grants SET remaining=remaining+? WHERE id=? AND (expires IS NULL OR expires>?)',(amount,grant_id,now))
            db.execute('UPDATE jobs SET state=? WHERE id=?',(state,job_id))
