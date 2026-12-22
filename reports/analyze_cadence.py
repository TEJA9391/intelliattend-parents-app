import math
import re
import sqlite3
from datetime import datetime
from pathlib import Path

SERVER_LOG = Path("reports/server-20261213.log")
PARENT_LOG = Path("reports/logcat-513eca4e.txt")
DB_PATH = Path(r"c:\Dev\IntelliAttend\Intelliattend-server\backend\local_dev.db")

WINDOW_START = datetime(2026, 12, 13, 23, 16, 12)
WINDOW_END = datetime(2026, 12, 13, 23, 19, 30)


def haversine_m(lat1, lon1, lat2, lon2):
    r = 6371000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def percentile(sorted_vals, p):
    if not sorted_vals:
        return None
    k = (len(sorted_vals) - 1) * p
    f = math.floor(k)
    c = math.ceil(k)
    if f == c:
        return sorted_vals[int(k)]
    return sorted_vals[f] * (c - k) + sorted_vals[c] * (k - f)


def parse_server_positions():
    lines = SERVER_LOG.read_text(encoding="utf-8", errors="replace").splitlines()
    ts_re = re.compile(r"^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2},\d{3}) - root - \[[^\]]+\] - INFO - ➡️ POST")
    timestamps = []
    for i, line in enumerate(lines):
        m = ts_re.match(line)
        if m and i + 1 < len(lines) and "/api/v1/transport/device/position" in lines[i + 1]:
            dt = datetime.strptime(m.group(1), "%Y-%m-%d %H:%M:%S,%f")
            if WINDOW_START <= dt <= WINDOW_END:
                timestamps.append(dt)
    return timestamps


def parse_parent_receipts():
    lines = PARENT_LOG.read_text(encoding="utf-8", errors="replace").splitlines()
    ws_lines = []
    osrm_lines = []
    transit_http_lines = []
    ts_re = re.compile(r"^12-13 (\d{2}:\d{2}:\d{2}\.\d{3})")
    for line in lines:
        m = ts_re.match(line)
        if not m:
            continue
        dt = datetime.strptime(f"2026-12-13 {m.group(1)}", "%Y-%m-%d %H:%M:%S.%f")
        if WINDOW_START <= dt <= WINDOW_END:
            low = line.lower()
            if "[ws]" in low or "websocket" in low or "bus_transit" in low:
                ws_lines.append((dt, line))
            if "router.project-osrm.org" in low or "roadrouteservice" in low:
                osrm_lines.append(line)
            if "/api/v1/parent/students/student-local-1/transit" in line and "uri:" in line:
                transit_http_lines.append(dt)
    return ws_lines, osrm_lines, transit_http_lines


def inspect_db_spread():
    conn = sqlite3.connect(DB_PATH)
    cur = conn.cursor()
    tables = [r[0] for r in cur.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()]
    pos_tables = [t for t in tables if "pos" in t.lower() or "bus" in t.lower() or "track" in t.lower()]
    print("Relevant DB tables:", pos_tables)
    # 23:16:12 to 23:19:30 IST -> 17:46:12 to 17:49:30 UTC
    for tbl in pos_tables:
        cols = [d[1] for d in cur.execute(f"PRAGMA table_info({tbl})").fetchall()]
        if "lat" in cols and ("lng" in cols or "lon" in cols):
            lng_col = "lng" if "lng" in cols else "lon"
            time_col = next((c for c in cols if "recorded" in c or "received" in c or "detected" in c), None)
            print(f"Table {tbl} cols={cols}")
            if time_col:
                rows = cur.execute(
                    f"SELECT {time_col}, lat, {lng_col} FROM {tbl} "
                    f"WHERE REPLACE({time_col}, 'T', ' ') >= '2026-12-13 17:46:12' "
                    f"AND REPLACE({time_col}, 'T', ' ') <= '2026-12-13 17:49:30' "
                    f"ORDER BY rowid ASC"
                ).fetchall()
                if not rows:
                    sample = cur.execute(f"SELECT {time_col}, lat, {lng_col} FROM {tbl} ORDER BY rowid DESC LIMIT 3").fetchall()
                    print(f"  Latest 3 rows in {tbl}: {sample}")
                print(f"  Window rows: {len(rows)}")
                if rows:
                    lat0, lon0 = rows[0][1], rows[0][2]
                    dists = [haversine_m(lat0, lon0, r[1], r[2]) for r in rows]
                    print(f"  First: ({lat0}, {lon0}) at {rows[0][0]}")
                    print(f"  Max spread from first: {max(dists):.2f} m")


def main():
    srv_ts = parse_server_positions()
    print(f"Server position count ({WINDOW_START.time()} - {WINDOW_END.time()}): {len(srv_ts)}")
    if len(srv_ts) >= 2:
        intervals = sorted([(srv_ts[i] - srv_ts[i - 1]).total_seconds() for i in range(1, len(srv_ts))])
        print(f"Intervals (s): count={len(intervals)}, min={intervals[0]:.3f}, "
              f"median={percentile(intervals, 0.5):.3f}, p95={percentile(intervals, 0.95):.3f}, "
              f"max={intervals[-1]:.3f}")
    ws_lines, osrm_lines, transit_http = parse_parent_receipts()
    print(f"Parent WS/bus_transit logcat lines in window: {len(ws_lines)}")
    for _, l in ws_lines[:10]:
        print("  WS:", l)
    print(f"Parent OSRM logcat lines in window: {len(osrm_lines)}")
    print(f"Parent HTTP /transit requests in window: {len(transit_http)}")
    inspect_db_spread()


if __name__ == "__main__":
    main()
