# -*- coding: utf-8 -*-
"""Robot Shop SLI prober — непрерывный синтетический мониторинг портала.

Каждые PROBE_INTERVAL секунд открывает портал (GET /) и каталог API
(GET /api/catalogue/products) на каждом стенде, считает коды ответов и
задержки, отдаёт метрики в формате Prometheus на :9113/metrics.

Рядом поднимается локальный Prometheus (load-test/prometheus-sli.yml),
который скрейпит :9113; Grafana читает его через datasource `robot-shop-sli`.
Там же подхватываются SLI свежего locust-прогона (*_stats.csv), поэтому
один агент закрывает и непрерывный мониторинг, и метрики нагрузочных тестов.

Запуск:  python3 load-test/sli_prober.py            (порт 9113)
"""
import collections
import csv
import glob
import json
import os
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs

TARGETS = {
    "prod-155": "http://10.77.165.155:8080",
    "test-240": "http://10.77.165.240:8080",
}
ENDPOINTS = {"portal": "/", "catalogue": "/api/catalogue/products"}
PROBE_INTERVAL = 10
WINDOW_5M = 30  # выборок в скользящем окне 5 минут (10 с * 30)
PORT = 9113

RESULTS_DIR = os.path.join(os.path.dirname(__file__), "results")
FRESH_SECONDS = 120

_lock = threading.Lock()
_codes = collections.defaultdict(collections.Counter)   # (target, endpoint) -> {code: n}
_last_lat = {}                                          # (target, endpoint) -> ms
_lat = collections.defaultdict(lambda: collections.deque(maxlen=WINDOW_5M))
_last_status = {}

# итоги последнего locust-прогона (SLI-3/SLI-6); приходят через POST /sli.
# Держатся постоянно, чтобы панели SLO-3/SLO-6 не пустели между прогонами;
# возраст прогона виден в robot_shop_sli_age_seconds.
# Персистентность: файл переживёт рестарт prober'а и перезагрузку машины.
_SLI_STATE = os.path.join(RESULTS_DIR, "sli_state.json")
_sli = {"ts": 0, "sessions_started": 0, "sessions_completed": 0, "elapsed_min": 0.0}


def _sli_load():
    try:
        with open(_SLI_STATE) as fh:
            _sli.update(json.load(fh))
    except (OSError, ValueError):
        pass


def _sli_save():
    try:
        with open(_SLI_STATE, "w") as fh:
            json.dump(_sli, fh)
    except OSError:
        pass

# имена locust-запросов -> метрики p95 на дашборде
CSV_P95_MAP = {
    "catalogue_products": "robot_shop_catalogue_p95_milliseconds",
    "cart_get": "robot_shop_cart_p95_milliseconds",
    "shipping_match": "robot_shop_shipping_p95_milliseconds",
    "payment_pay": "robot_shop_payment_p95_milliseconds",
}


def percentile(values, p):
    if not values:
        return None
    s = sorted(values)
    idx = max(0, min(len(s) - 1, int(round(p / 100.0 * len(s) + 0.5)) - 1))
    return s[idx]


def probe_once(name, base):
    for endpoint, path in ENDPOINTS.items():
        t0 = time.monotonic()
        code = "error"
        try:
            req = urllib.request.Request(
                base + path, headers={"User-Agent": "robot-shop-sli-prober/1.0"})
            with urllib.request.urlopen(req, timeout=8) as r:
                r.read(65536)
                code = str(r.status)
        except urllib.error.HTTPError as e:
            code = str(e.code)
        except Exception:
            code = "error"
        dt = (time.monotonic() - t0) * 1000.0
        with _lock:
            _codes[(name, endpoint)][code] += 1
            _last_lat[(name, endpoint)] = dt
            _lat[(name, endpoint)].append(dt)
            if endpoint == "portal":
                _last_status[name] = code


def prober_loop():
    while True:
        threads = [threading.Thread(target=probe_once, args=(n, b), daemon=True)
                   for n, b in TARGETS.items()]
        for t in threads:
            t.start()
        for t in threads:
            t.join()
        time.sleep(PROBE_INTERVAL)


def latest_csv():
    files = glob.glob(os.path.join(RESULTS_DIR, "*_stats.csv"))
    if not files:
        return None, 0
    f = max(files, key=os.path.getmtime)
    age = time.time() - os.path.getmtime(f)
    return (f, age) if age < FRESH_SECONDS else (None, age)


def csv_metrics_lines():
    """SLI свежего locust-прогона (шлюз постоянно меряет сам prober)."""
    f, age = latest_csv()
    if not f:
        return ["# no fresh locust stats csv (run load test with --csv)"]
    lines = [f"robot_shop_stats_age_seconds {age:.0f}"]
    try:
        with open(f, newline="") as fh:
            rows = list(csv.DictReader(fh))
    except Exception:
        return lines
    total = None
    pay_rps = 0.0
    for r in rows:
        name = r.get("Name", "")
        if name == "Aggregated":
            total = r
        if name == "payment_pay":
            try:
                pay_rps = float(r.get("Current RPS", 0) or 0)
            except ValueError:
                pass
        metric = CSV_P95_MAP.get(name)
        if metric:
            try:
                lines.append(f"{metric} {float(r.get('95%', 0) or 0):.1f}")
            except ValueError:
                pass
    if total:
        reqs = int(total.get("Request Count", 0) or 0)
        fails = int(total.get("Failure Count", 0) or 0)
        if reqs:
            lines.append(
                f"robot_shop_request_fail_ratio_percent {100.0 * fails / reqs:.3f}")
        lines.append(f"robot_shop_purchases_per_minute {pay_rps * 60:.1f}")
    return lines


def prober_metrics_lines():
    lines = []
    for name in TARGETS:
        portal_lat = list(_lat[(name, "portal")])
        ok = sum(n for c, n in _codes[(name, "portal")].items()
                 if c.startswith(("2", "3")))
        total = sum(_codes[(name, "portal")].values())
        avail = 100.0 * ok / total if total else 0.0
        p95 = percentile(portal_lat, 95)
        avg = sum(portal_lat) / len(portal_lat) if portal_lat else None
        last = _last_lat.get((name, "portal"))
        lines.append(f'robot_shop_portal_probe_up{{target="{name}"}} '
                     f'{1 if _last_status.get(name, "error").startswith("2") else 0}')
        # числовой код последнего ответа главной страницы (0 = нет ответа)
        last_code = _last_status.get(name, "0")
        lines.append(f'robot_shop_portal_last_code{{target="{name}",endpoint="portal"}} '
                     f'{last_code if last_code.isdigit() else 0}')
        lines.append(f'robot_shop_gateway_availability_percent{{target="{name}"}} {avail:.3f}')
        if p95 is not None:
            lines.append(f'robot_shop_gateway_p95_milliseconds{{target="{name}"}} {p95:.1f}')
        for endpoint in ENDPOINTS:
            for code, n in _codes[(name, endpoint)].items():
                lines.append(
                    f'robot_shop_portal_http_responses_total{{target="{name}",'
                    f'endpoint="{endpoint}",code="{code}"}} {n}')
            lat = list(_lat[(name, endpoint)])
            if last is not None and endpoint == "portal":
                lines.append(f'robot_shop_portal_response_last_milliseconds'
                             f'{{target="{name}",endpoint="{endpoint}"}} {last:.1f}')
            p = percentile(lat, 95)
            a = sum(lat) / len(lat) if lat else None
            if p is not None:
                lines.append(f'robot_shop_portal_response_p95_milliseconds'
                             f'{{target="{name}",endpoint="{endpoint}"}} {p:.1f}')
            if a is not None:
                lines.append(f'robot_shop_portal_response_avg_milliseconds'
                             f'{{target="{name}",endpoint="{endpoint}"}} {a:.1f}')
    # SLI-3 / SLI-6 последнего locust-прогона (SLO-3, SLO-6)
    if _sli["sessions_started"]:
        rate = 100.0 * _sli["sessions_completed"] / _sli["sessions_started"]
        lines.append(f'robot_shop_session_success_percent {rate:.2f}')
        lines.append(f'robot_shop_sessions_completed_total {_sli["sessions_completed"]}')
        lines.append(f'robot_shop_sessions_started_total {_sli["sessions_started"]}')
    if _sli["ts"]:
        lines.append(f'robot_shop_sli_age_seconds {max(time.time() - _sli["ts"], 0):.0f}')
        if _sli["elapsed_min"] > 0:
            rpm = _sli["sessions_completed"] / _sli["elapsed_min"]
            lines.append(f'robot_shop_purchases_per_minute {rpm:.1f}')
    return lines


class Handler(BaseHTTPRequestHandler):
    def _body(self, text, ctype="text/plain; version=0.0.4", code=200):
        body = text.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/metrics":
            with _lock:
                lines = (["# HELP robot_shop_sli Robot Shop synthetic SLI (prober + locust)",
                          "# TYPE robot_shop_sli gauge"]
                         + prober_metrics_lines() + csv_metrics_lines())
            self._body("\n".join(lines))
        elif self.path in ("/-/healthy", "/-/ready"):
            self._body("prober is Healthy\n")
        elif self.path.startswith("/health"):
            self._body(json.dumps({"status": "ok"}), "application/json")
        else:
            self.send_response(404)
            self.end_headers()

    def do_POST(self):
        if self.path == "/sli":
            length = int(self.headers.get("Content-Length", 0) or 0)
            try:
                data = json.loads(self.rfile.read(length) or b"{}")
                with _lock:
                    _sli["ts"] = int(data.get("ts") or time.time())
                    _sli["sessions_started"] = int(data.get("sessions_started") or 0)
                    _sli["sessions_completed"] = int(data.get("sessions_completed") or 0)
                    _sli["elapsed_min"] = float(data.get("elapsed_min") or 0.0)
                    _sli_save()
                self._body('{"status":"ok"}', "application/json")
            except Exception as e:
                self._body(f'{{"status":"error","message":"{e}"}}',
                           "application/json", code=400)
            return
        # минимальный ответ для health-check Grafana; PromQL исполняет
        # локальный Prometheus, Grafana ходит в него, а не сюда
        length = int(self.headers.get("Content-Length", 0) or 0)
        if length:
            self.rfile.read(length)
        self._body('{"status":"success","data":{"resultType":"vector","result":[]}}',
                   "application/json")

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    _sli_load()
    for name, base in TARGETS.items():
        threading.Thread(target=prober_loop if False else lambda n=name, b=base: probe_once(n, b), daemon=True).start()
    threading.Thread(target=prober_loop, daemon=True).start()
    print(f"SLI prober on :{PORT}/metrics -> targets {list(TARGETS)}")
    HTTPServer(("0.0.0.0", PORT), Handler).serve_forever()