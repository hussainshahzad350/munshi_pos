"""Direct SQL v1->v2 migration integrity; independent from the Drift writer."""
from contextlib import closing
import pathlib
import sqlite3
import tempfile
import unittest

ROOT = pathlib.Path(__file__).parents[3]
SQL = ROOT / 'packages/pos_data/sql'


class UpgradeTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(dir=ROOT)
        self.path = pathlib.Path(self.tmp.name) / 'synthetic.sqlite'
        with closing(sqlite3.connect(self.path)) as db:
            db.executescript((SQL / '001_foundation.sql').read_text())
            db.execute("INSERT INTO parties VALUES ('c','customer','Synthetic customer')")
            db.execute("INSERT INTO documents VALUES ('d','r','customer_opening','manager','2026-10-01','2026-10-28','Asia/Karachi','synthetic',NULL)")
            db.execute("INSERT INTO party_entries VALUES ('e','d','c','opening',12345)")
            db.commit()

    def tearDown(self):
        self.tmp.cleanup()

    def test_upgrade_preserves_posted_opening_and_immutability(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            db.executescript((SQL / '002_positive_stock.sql').read_text())
            self.assertEqual(db.execute('PRAGMA user_version').fetchone()[0], 2)
            self.assertEqual(db.execute('SELECT balance_paisa FROM party_balances').fetchone()[0], 12345)
            self.assertEqual(db.execute('SELECT effective_at FROM documents').fetchone()[0], '2026-10-01')
            with self.assertRaises(sqlite3.IntegrityError):
                db.execute("UPDATE documents SET effective_at='2000-01-01'")
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone()[0], 'ok')
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])

    def test_returns_upgrade_preserves_history(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.executescript((SQL / '002_positive_stock.sql').read_text())
            db.executescript((SQL / '003_returns.sql').read_text())
            self.assertEqual(db.execute('PRAGMA user_version').fetchone()[0], 3)
            self.assertEqual(db.execute('SELECT balance_paisa FROM party_balances').fetchone()[0], 12345)
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone()[0], 'ok')

    def test_interrupted_returns_upgrade(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.executescript((SQL / '002_positive_stock.sql').read_text())
        self._interrupt('003_returns.sql',2,'sale_returns')

    def test_interrupted_cash_upgrade(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            db.executescript((SQL / '002_positive_stock.sql').read_text())
            db.executescript((SQL / '003_returns.sql').read_text())
        self._interrupt('004_cash_collections.sql',3,'shifts')

    def test_cash_upgrade_preserves_history(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            for name in ['002_positive_stock.sql','003_returns.sql','004_cash_collections.sql']:
                db.executescript((SQL / name).read_text())
            self.assertEqual(db.execute('PRAGMA user_version').fetchone()[0],4)
            self.assertEqual(db.execute('SELECT balance_paisa FROM party_balances').fetchone()[0],12345)
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(),[])

    def test_interrupted_ddl_rolls_back_version_and_all_new_tables(self):
        self._interrupt('002_positive_stock.sql',1,'purchase_sources')

    def test_exchange_upgrade_and_interruption(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            for name in ['002_positive_stock.sql','003_returns.sql','004_cash_collections.sql']:
                db.executescript((SQL / name).read_text())
        self._interrupt('005_equal_exchange.sql',4,'equal_exchanges')
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            db.executescript((SQL / '005_equal_exchange.sql').read_text())
            self.assertEqual(db.execute('PRAGMA user_version').fetchone()[0],5)
            self.assertEqual(db.execute('SELECT balance_paisa FROM party_balances').fetchone()[0],12345)
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(),[])

    def test_collection_correction_upgrade_and_interruption(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            for name in ['002_positive_stock.sql','003_returns.sql','004_cash_collections.sql','005_equal_exchange.sql']:
                db.executescript((SQL / name).read_text())
        self._interrupt('006_collection_corrections.sql',5,'collection_reattributions')
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            db.executescript((SQL / '006_collection_corrections.sql').read_text())
            self.assertEqual(db.execute('PRAGMA user_version').fetchone()[0],6)
            self.assertEqual(db.execute('SELECT balance_paisa FROM party_balances').fetchone()[0],12345)
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(),[])

    def test_waiver_upgrade_and_interruption(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            for name in ['002_positive_stock.sql','003_returns.sql','004_cash_collections.sql','005_equal_exchange.sql','006_collection_corrections.sql']:
                db.executescript((SQL / name).read_text())
        self._interrupt('007_customer_waivers.sql',6,'customer_waivers')
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            db.executescript((SQL / '007_customer_waivers.sql').read_text())
            self.assertEqual(db.execute('PRAGMA user_version').fetchone()[0],7)
            self.assertEqual(db.execute('SELECT balance_paisa FROM party_balances').fetchone()[0],12345)
            self.assertEqual(db.execute('SELECT waiver_loss_paisa FROM recorded_earnings').fetchone()[0],0)
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(),[])

    def test_authentication_upgrade_and_interruption(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            for name in ['002_positive_stock.sql','003_returns.sql','004_cash_collections.sql','005_equal_exchange.sql','006_collection_corrections.sql','007_customer_waivers.sql']:
                db.executescript((SQL / name).read_text())
        self._interrupt('008_authentication.sql',7,'auth_users')
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            db.executescript((SQL / '008_authentication.sql').read_text())
            self.assertEqual(db.execute('PRAGMA user_version').fetchone()[0],8)
            self.assertEqual(db.execute('SELECT count(*) FROM auth_users').fetchone()[0],0)
            self.assertEqual(db.execute('SELECT count(*) FROM auth_grants').fetchone()[0],0)
            self.assertEqual(db.execute('SELECT balance_paisa FROM party_balances').fetchone()[0],12345)
            self.assertEqual(db.execute('SELECT * FROM auth_reconciliation').fetchall(),[])

    def test_shop_setup_upgrade_and_interruption(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            for name in ['002_positive_stock.sql','003_returns.sql','004_cash_collections.sql','005_equal_exchange.sql','006_collection_corrections.sql','007_customer_waivers.sql','008_authentication.sql']:
                db.executescript((SQL / name).read_text())
        self._interrupt('009_shop_setup.sql',8,'shop_configuration')
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            db.executescript((SQL / '009_shop_setup.sql').read_text())
            self.assertEqual(db.execute('PRAGMA user_version').fetchone()[0],9)
            self.assertEqual(db.execute('SELECT count(*) FROM shop_configuration').fetchone()[0],0)
            self.assertEqual(db.execute('SELECT balance_paisa FROM party_balances').fetchone()[0],12345)
            self.assertEqual(db.execute('SELECT * FROM shop_setup_reconciliation').fetchall(),[])

    def test_account_setup_upgrade_and_interruption(self):
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            for name in ['002_positive_stock.sql','003_returns.sql','004_cash_collections.sql','005_equal_exchange.sql','006_collection_corrections.sql','007_customer_waivers.sql','008_authentication.sql','009_shop_setup.sql']:
                db.executescript((SQL / name).read_text())
        self._interrupt('010_account_setup.sql',9,'account_setup_openings')
        with closing(sqlite3.connect(self.path)) as db:
            db.execute('PRAGMA foreign_keys=ON')
            db.executescript((SQL / '010_account_setup.sql').read_text())
            self.assertEqual(db.execute('PRAGMA user_version').fetchone()[0],10)
            self.assertEqual(db.execute('SELECT count(*) FROM account_setup_openings').fetchone()[0],0)
            self.assertEqual(db.execute('SELECT balance_paisa FROM party_balances').fetchone()[0],12345)
            self.assertEqual(db.execute('SELECT * FROM account_setup_reconciliation').fetchall(),[])

    def _interrupt(self, filename, original_version, absent_table):
        statements = []
        pending = ''
        for line in (SQL / filename).read_text().splitlines(True):
            pending += line
            if sqlite3.complete_statement(pending):
                statements.append(pending)
                pending = ''
        self.assertFalse(pending.strip())
        for boundary in range(1, len(statements)):
            with closing(sqlite3.connect(self.path)) as db:
                db.execute('PRAGMA foreign_keys=ON')
                for statement in statements[:boundary]:
                    db.execute(statement)
                # Close without commit at each actual DDL boundary.
            with closing(sqlite3.connect(self.path)) as reopened:
                self.assertEqual(reopened.execute('PRAGMA user_version').fetchone()[0], original_version)
                self.assertEqual(reopened.execute('SELECT count(*) FROM sqlite_master WHERE name=?',(absent_table,)).fetchone()[0], 0)
                self.assertEqual(reopened.execute('SELECT balance_paisa FROM party_balances').fetchone()[0], 12345)


if __name__ == '__main__':
    unittest.main(verbosity=2)
