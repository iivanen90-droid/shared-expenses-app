"""Run against a new disposable PostgreSQL cluster. Requires psycopg 3 and PostgreSQL on PATH."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import secrets
import socket
import subprocess
import tempfile
import time
import uuid

import psycopg

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"


def initialize(db):
    db.execute("""
        create role anon;
        create role authenticated;
        create schema auth;
        create table auth.users(id uuid primary key, email text);
        create function auth.uid() returns uuid language sql stable as
          $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
        grant usage on schema auth to anon, authenticated;
        create publication supabase_realtime;
    """)
    for migration in sorted(MIGRATIONS.glob("*.sql")):
        if migration.name == "20261230071847_group_sync_signals.sql":
            return migration
        db.execute(migration.read_text(encoding="utf-8"))
    raise RuntimeError("Missing sync signals migration")


def invite(db, owner):
    db.execute("insert into auth.users(id) values (%s)", (owner,))
    db.execute("set role authenticated")
    db.execute("select set_config('request.jwt.claim.sub', %s, false)", (str(owner),))
    group = uuid.uuid4()
    result = db.execute("""
        select public.create_group_invitation(%s, '{
          "name":"Trip","emoji":"T","currency_code":"UAH",
          "participants":[{"key":0,"name":"Owner"}],"next_key":1,"admin_key":0
        }'::jsonb, '[]'::jsonb, null)
    """, (group,)).fetchone()[0]
    assert result["status"] == "ok", result["status"]
    return group, result["token"]


def join(db, token):
    return db.execute("select public.join_shared_group(%s, 'Guest')", (token,)).fetchone()[0]


def wait_for_overlap(control, workers):
    # Before the fix both sessions wait for the table. With ordered locking
    # one waits for the table and the other waits for the first session.
    deadline = time.monotonic() + 8
    while time.monotonic() < deadline:
        blocked = control.execute("""
            select count(*) from pg_stat_activity
            where pid = any(%s) and cardinality(pg_blocking_pids(pid)) > 0
        """, (workers,)).fetchone()[0]
        if blocked == 2:
            return
        time.sleep(0.02)
    raise AssertionError("The two join requests did not overlap")


def check(control, a, b, upgrade=None):
    owner_a, owner_b = sorted([uuid.uuid4(), uuid.uuid4()])
    group_a, token_a = invite(a, owner_a)
    group_b, token_b = invite(b, owner_b)
    if upgrade:
        control.execute(upgrade.read_text(encoding="utf-8"))
    versions = control.execute(
        "select account_id, version from public.group_sync_signals where account_id = any(%s)",
        ([owner_a, owner_b],),
    ).fetchall()
    assert len(versions) == 2
    if upgrade:
        assert all(version == 0 for _, version in versions)
    workers = [a.info.backend_pid, b.info.backend_pid]
    with ThreadPoolExecutor(max_workers=2) as pool:
        with control.transaction():
            control.execute("lock table public.group_participants in share mode")
            first = pool.submit(join, a, token_b)
            second = pool.submit(join, b, token_a)
            wait_for_overlap(control, workers)
        for request in (first, second):
            result = request.result()
            assert result["status"] == "ok", result["status"]

    for owner, before in versions:
        version = control.execute(
            "select version from public.group_sync_signals where account_id = %s", (owner,)
        ).fetchone()[0]
        assert version == before + 2, (before, version)

    for group in (group_a, group_b):
        members = control.execute("""
            select user_id from public.group_memberships where group_id = %s order by user_id
        """, (group,)).fetchall()
        assert members == [(owner_a,), (owner_b,)], members


def main():
    with tempfile.TemporaryDirectory(prefix="group-join-") as folder:
        password = secrets.token_urlsafe(32)
        key = Path(folder) / "password"
        key.write_text(password, encoding="ascii")
        data = str(Path(folder) / "data")
        subprocess.run(["initdb", "-D", data, "-U", "tester", "-A", "scram-sha-256",
                        "--pwfile", str(key), "--no-locale", "-E", "UTF8"], check=True,
                       stdout=subprocess.DEVNULL)
        key.unlink()
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        ctl = ["pg_ctl", "-D", data, "-w"]
        options = f"-h 127.0.0.1 -p {port} -c wal_level=logical -c deadlock_timeout=300ms"
        subprocess.run([*ctl, "-l", str(Path(folder) / "server.log"), "-o", options, "start"], check=True)
        try:
            def connect():
                return psycopg.connect(host="127.0.0.1", hostaddr="127.0.0.1", port=port, user="tester", password=password,
                                       dbname="postgres", autocommit=True, options="-c statement_timeout=15000")

            with connect() as control, connect() as a, connect() as b:
                print("PostgreSQL", control.execute("show server_version").fetchone()[0])
                upgrade = initialize(control)
                for i in range(4):
                    check(control, a, b, upgrade if i == 0 else None)
                    a.execute("reset role")
                    b.execute("reset role")
                    scenario = "existing groups" if i == 0 else "new groups"
                    print(f"Concurrent reciprocal joins passed ({i + 1}/4, {scenario})")
        except psycopg.Error as error:
            print(error.sqlstate, error.diag.message_primary, error.diag.message_detail)
            raise
        finally:
            subprocess.run([*ctl, "stop", "-m", "fast"], check=True)


if __name__ == "__main__":
    main()
