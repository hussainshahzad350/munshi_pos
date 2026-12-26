"""Direct SQLite regression suite. Not a substitute for Dart repository tests."""
import pathlib
import sqlite3
import tempfile
import unittest
from contextlib import closing

SCHEMA = pathlib.Path(__file__).parents[1] / 'sql/001_foundation.sql'


class SchemaTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(dir=pathlib.Path(__file__).parents[3])
        self.path = pathlib.Path(self.tmp.name) / 'shop.sqlite'
        self.db = sqlite3.connect(self.path)
        self.db.executescript(SCHEMA.read_text())
        self.db.execute("INSERT INTO parties VALUES ('c','customer','Synthetic customer')")
        self.db.execute("INSERT INTO money_accounts VALUES ('cash','Cash drawer','cash',1)")
        self.db.execute("INSERT INTO products VALUES ('rice','Synthetic rice','g')")
        self.db.commit()

    def tearDown(self):
        self.db.close()
        self.tmp.cleanup()

    def document(self, key='d', kind='test'):
        self.db.execute('INSERT INTO documents VALUES (?,?,?,?,?,?,?,?,?)',
                        (key, key, kind, 'synthetic-manager', '2026-10-28',
                         '2026-10-28T12:00:00Z', 'Asia/Karachi', 'synthetic test', None))

    def test_fresh_version_and_runtime_configuration(self):
        self.assertEqual(self.db.execute('PRAGMA user_version').fetchone()[0], 1)
        self.assertEqual(self.db.execute('PRAGMA foreign_keys').fetchone()[0], 1)
        self.assertEqual(self.db.execute('PRAGMA synchronous').fetchone()[0], 2)
        self.assertEqual(self.db.execute('PRAGMA journal_mode').fetchone()[0], 'wal')
        self.assertEqual(self.db.execute('PRAGMA integrity_check').fetchone()[0], 'ok')

    def test_fractional_money_and_quantity_rejected_directly(self):
        self.document()
        for value in (12.5, 1000000000001):
            with self.assertRaises(sqlite3.IntegrityError):
                self.db.execute("INSERT INTO money_events VALUES ('m','d','receipt','cash',?)", (value,))
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("INSERT INTO stock_movements VALUES ('s','d','rice','saleable','opening',1.5,100)")

    def test_posted_history_and_original_date_are_immutable(self):
        self.document()
        self.db.execute("INSERT INTO party_entries VALUES ('p','d','c','charge',10000)")
        self.db.execute("INSERT INTO money_events VALUES ('m','d','receipt','cash',5000)")
        for table in ('documents', 'party_entries', 'money_events'):
            with self.assertRaises(sqlite3.IntegrityError):
                self.db.execute(f'DELETE FROM {table}')
        for sql in ("UPDATE documents SET effective_at='2000-01-01'", 
                    "UPDATE party_entries SET amount_paisa=1", "UPDATE money_events SET amount_paisa=1"):
            with self.assertRaises(sqlite3.IntegrityError): self.db.execute(sql)

    def test_opening_only_customer_no_money_no_stock(self):
        self.document(kind='customer_opening')
        self.db.execute("INSERT INTO party_entries VALUES ('p','d','c','opening',200000)")
        self.assertEqual(self.db.execute('SELECT balance_paisa FROM party_balances').fetchone()[0],200000)
        self.assertEqual(self.db.execute('SELECT balance_paisa FROM expected_money').fetchone()[0],0)
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("INSERT INTO money_events VALUES ('m','d','receipt','cash',200000)")
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("INSERT INTO stock_movements VALUES ('s','d','rice','saleable','opening',1,100)")

    def test_missing_and_orphan_cache_detected(self):
        self.document()
        self.db.execute("INSERT INTO stock_movements VALUES ('s','d','rice','saleable','opening',1000,25000)")
        self.assertEqual(len(self.db.execute('SELECT * FROM stock_reconciliation').fetchall()),1)
        self.db.execute("INSERT INTO stock_balances VALUES ('rice','saleable',1000,25000)")
        self.assertEqual(self.db.execute('SELECT * FROM stock_reconciliation').fetchall(),[])
        self.db.execute("INSERT INTO stock_balances VALUES ('rice','quarantine',1,100)")
        self.assertEqual(len(self.db.execute('SELECT * FROM stock_reconciliation').fetchall()),1)

    def test_canonical_source_uniqueness(self):
        self.document()
        self.db.execute("INSERT INTO money_events VALUES ('m','d','receipt','cash',5000)")
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("INSERT INTO money_events VALUES ('m2','d','receipt','cash',5000)")

    def test_account_opening_once_not_shift_inflow(self):
        self.document(kind='account_opening')
        self.db.execute("INSERT INTO account_openings VALUES ('cash','d',500000)")
        self.assertEqual(self.db.execute('SELECT balance_paisa FROM expected_money').fetchone()[0],500000)
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("INSERT INTO account_openings VALUES ('cash','d',500000)")

    def test_atomic_rollback_at_each_foundation_write_boundary(self):
        writes = [
            ("INSERT INTO documents VALUES ('d','d','test','actor','2026-10-28','now','Asia/Karachi','test',NULL)",()),
            ("INSERT INTO party_entries VALUES ('p','d','c','charge',100000)",()),
            ("INSERT INTO money_events VALUES ('m','d','receipt','cash',50000)",()),
            ("INSERT INTO requests VALUES ('d','canonical payload','d')",()),
        ]
        for boundary in range(1,len(writes)+1):
            self.db.execute('BEGIN IMMEDIATE')
            for sql, args in writes[:boundary]: self.db.execute(sql,args)
            self.db.rollback()
            for table in ('documents','party_entries','money_events','requests'):
                self.assertEqual(self.db.execute(f'SELECT count(*) FROM {table}').fetchone()[0],0)

    def test_consistent_snapshot_restore_and_reopen(self):
        self.document(kind='customer_opening')
        self.db.execute("INSERT INTO party_entries VALUES ('p','d','c','opening',200000)")
        self.db.commit()
        restored_path=pathlib.Path(self.tmp.name)/'restored.sqlite'
        with closing(sqlite3.connect(restored_path)) as target: self.db.backup(target)
        with closing(sqlite3.connect(restored_path)) as restored:
            self.assertEqual(restored.execute('PRAGMA integrity_check').fetchone()[0],'ok')
            self.assertEqual(restored.execute('PRAGMA foreign_key_check').fetchall(),[])
            self.assertEqual(restored.execute('SELECT balance_paisa FROM party_balances').fetchone()[0],200000)


if __name__ == '__main__':
    print(f'Database tests: Python SQLite {sqlite3.sqlite_version}; synthetic temporary files only', flush=True)
    unittest.main(verbosity=2)
