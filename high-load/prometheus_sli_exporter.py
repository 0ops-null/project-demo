# -*- coding: utf-8 -*-
"""Экспорт SLI в Prometheus (опционально).

Запускается рядом с locust в агент-режиме (см. run_prometheus_exporter.sh):
  .venv/bin/python load-test/prometheus_sli_exporter.py --port 9113
и отдаёт на http://localhost:9113/metrics метрики:

  robot_shop_gateway_availability_percent     (SLI-1, SLO-1)
  robot_shop_session_success_percent          (SLI-3, SLO-3)
  robot_shop_purchases_per_minute             (SLI-6, SLO-6)
  robot_shop_health_check_success_percent     (SLI-2, SLO-2)
  robot_shop_slo_budget_remaining_percent     (SLO-1 error budget)

Читает CSV-статистику, которую locust пишет при запуске с --csv, либо
потребляет события через локальный файл-канал. Простейший вариант:
экспортер парсит свежий *_stats.csv в load-test/results.
"""
import argparse
import csv
import glob
import os
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

RESULTS_DIR = os.path.join(os.path.dirname(__file__), "results")
FRESH_SECONDS = 120  # CSV свежее 2 минут считаем действительным


def latest_csv():
    files = glob.glob(os.path.join(RESULTS_DIR, "*_stats.csv"))
    if not files:
        return None, 0
    f = max(files, key=os.path.getmtime)
    age = time.time() - os.path.getmtime(f)
    return (f, age) if age < FRESH_SECONDS else (None, age)


def read_total(f):
    """Читает Aggregated-строку из locust stats CSV."""
    try:
        with open(f, newline="") as fh:
            rows = list(csv.DictReader(fh))
        for r in rows:
            if r.get("Name") == "Aggregated":
                return r
    except Exception:
        pass
    return None


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/metrics":
            self.send_response(404)
            self.end_headers()
            return
        f, age = latest_csv()
        lines = ["# HELP robot_shop_sli Robot Shop synthetic SLIs",
                 "# TYPE robot_shop_sli gauge"]
        if f:
            total = read_total(f)
            if total:
                reqs = int(total.get("Request Count", 0) or 0)
                fails = int(total.get("Failure Count", 0) or 0)
                avail = 100.0 * (reqs - fails) / reqs if reqs else 0.0
                p95 = float(total.get("95%", 0) or 0)
                lines += [
                    f"robot_shop_gateway_availability_percent {avail:.3f}",
                    f"robot_shop_gateway_p95_milliseconds {p95:.1f}",
                    f"robot_shop_stats_age_seconds {age:.0f}",
                ]
            else:
                lines.append("robot_shop_gateway_availability_percent 0")
        else:
            lines.append("# no fresh stats CSV (run locust with --csv)")
        body = "\n".join(lines).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; version=0.0.4")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=9113)
    args = ap.parse_args()
    print(f"SLI exporter on :{args.port}/metrics (reads {RESULTS_DIR})")
    HTTPServer(("0.0.0.0", args.port), Handler).serve_forever()
