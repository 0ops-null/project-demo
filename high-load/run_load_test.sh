#!/usr/bin/env bash
# =============================================================================
# Robot Shop — нагрузочное тестирование (профили согласованы с SLA/SLO)
# Usage:
#   ./load-test/run_load_test.sh smoke|load|stress|soak [HOST]
#   HOST по умолчанию: http://10.77.165.155:8080 (prod-эквивалент)
#   Тестовый стенд:    http://10.77.165.240:8080
# Примеры:
#   ./load-test/run_load_test.sh smoke
#   ./load-test/run_load_test.sh load  http://10.77.165.240:8080
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE="${1:-smoke}"
HOST="${2:-${TARGET_HOST:-http://10.77.165.155:8080}}"
OUT="load-test/results"
mkdir -p "$OUT"
TS=$(date +%Y%m%d_%H%M%S)
REPORT="$OUT/${PROFILE}_${TS}"
LOCUST=".venv/bin/locust"
[ -x "$LOCUST" ] || LOCUST="locust"

case "$PROFILE" in
  # Смоук: проверка живости и корректности сценария. 1 пользователь, 30 с.
  smoke)
    USERS=1;  SPAWN=1;   DUR=30s ;;
  # Номинальная нагрузка: 30 пользователей ≈ 60-75 заказов/мин. Ёмкость стенда
  # (узкое место — shipping, 0.2 CPU): деградация p95 после ~20-30 пользователей.
  load)
    USERS=30; SPAWN=5;   DUR=10m ;;
  # Стресс: ступени до точки деградации (ёмкость, SLA-4). 20 u/мин шаг.
  stress)
    USERS=100; SPAWN=10; DUR=15m; STAGES="10u:2m,20u:2m,30u:3m,50u:3m,100u:5m" ;;
  # Soak: длительная стабильность, утечки памяти, дрейф задержек (SLO-7).
  soak)
    USERS=20; SPAWN=2;   DUR=2h ;;
  *)
    echo "Профиль '$PROFILE' не известен: smoke|load|stress|soak"; exit 1 ;;
esac

echo "== Robot Shop load test: $PROFILE =="
echo "   host=$HOST users=$USERS spawn=$SPAWN duration=$DUR"
echo "   отчёт: ${REPORT}.html"

ARGS=( -f load-test/locustfile.py --host "$HOST" --headless
       -u "$USERS" -r "$SPAWN" -t "$DUR"
       --html "${REPORT}.html" --csv "${REPORT}" )

if [ -n "${STAGES:-}" ]; then
  # ступени для stress-профиля (locust --shape)
  export ROBOT_SHOP_STAGES="$STAGES"
  ARGS+=( --shape-class load-test.shapes.StressShape )
fi

"$LOCUST" "${ARGS[@]}"

# Краткая выжимка из CSV
if [ -f "${REPORT}_stats.csv" ]; then
  echo "== Сводка (топ-10 медленных endpoint'ов) =="
  python3 - "${REPORT}_stats.csv" <<'PY'
import csv, sys
rows = list(csv.DictReader(open(sys.argv[1])))
rows = [r for r in rows if r.get("Type") == "GET" or r.get("Type") == "POST" or r.get("Type") == "PUT"]
rows.sort(key=lambda r: float(r["95%"] or 0), reverse=True)
print(f"{'Name':42s} {'reqs':>6s} {'fails':>6s} {'med':>6s} {'p95':>6s} {'p99':>7s}")
for r in rows[:10]:
    print(f"{r['Name'][:42]:42s} {r['Request Count']:>6s} {r['Failure Count']:>6s} "
          f"{r['Median Response Time']:>6s} {r['95%']:>6s} {r['99%']:>7s}")
PY
fi
echo "Готово. HTML-отчёт: ${REPORT}.html; SLI-сводка — в выводе выше."
