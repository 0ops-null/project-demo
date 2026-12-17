# Robot Shop — нагрузочное тестирование

## Состав

| Файл | Назначение |
|---|---|
| `locustfile.py` | Сценарий покупателя (Locust) + SLI-аккумуляторы и итоговая SLI-сводка |
| `shapes.py` | Ступенчатый профиль для stress-теста (`StressShape`) |
| `run_load_test.sh` | Обёртка с профилями: smoke / load / stress / soak |
| `prometheus_sli_exporter.py` | Экспортёр SLI в формате Prometheus (порт 9113) |
| `results/` | HTML-отчёты и CSV |

## Быстрый старт

```bash
# 1. Смоук — проверить, что стенд жив и сценарий корректен (1 пользователь, 30 c)
./load-test/run_load_test.sh smoke

# 2. Номинальная нагрузка — проверка SLO-6: 30 пользователей / ~60 заказов в минуту
./load-test/run_load_test.sh load

# 3. Стресс — ступени 10→20→30→50→100 пользователей, поиск точки деградации
./load-test/run_load_test.sh stress

# 4. Soak — 2 часа под 20 пользователями (дрейф задержек, утечки)
./load-test/run_load_test.sh soak
```

Другой стенд (тестовый кластер):

```bash
./load-test/run_load_test.sh load http://10.77.165.240:8080
```

Локальный web-UI Locust (интерактивно, с графиками):

```bash
.venv/bin/locust -f load-test/locustfile.py --host http://10.77.165.155:8080
# открыть http://localhost:8089
```

## Что измеряется (связь с SLA/SLO)

Сценарий `purchase_journey` повторяет путь покупателя:

```
GET /                                   → SLI-1 доступность шлюза
GET /api/user/uniqueid                  → анонимная сессия
GET /api/catalogue/products|product/:sku → SLI-5 каталог p95 ≤ 300 мс
PUT /api/ratings/api/rate/:sku/:score   → голосование (30 % сессий)
GET /api/ratings/api/fetch/:sku         → рейтинг товара
GET /api/cart/add/:uid/:sku/1           → SLI-5 корзина p95 ≤ 300 мс
GET /api/cart/cart/:uid, cart/update    → просмотр/правка корзины
GET /api/shipping/codes                 → список стран
GET /api/shipping/match/:code/:prefix   → SLI-5 доставка p95 ≤ 2500 мс (как UI autocomplete)
GET /api/shipping/calc/:uuid            → расчёт стоимости
POST /api/shipping/confirm/:uid         → подтверждение заказа
POST /api/payment/pay/:uid              → SLI-5 оплата p95 ≤ 1500 мс
```

Каждые ~5 циклов пользователь прогоняет `health_probe` — опрос 6 health-эндпоинтов (SLI-2).

В конце теста печатается **SLI SUMMARY** — фактические значения против SLO:

```
SLI-1 gateway availability : 100.00 %  (SLO-1 >= 99.5 %)
SLI-3 purchase sessions    : 100.00 %  (SLO-3 >= 97 %)
SLI-6 throughput           :  46.8 orders/min (SLO-6: 60 @ 30 users)
SLI-4 gateway p95          :  10 ms (SLO <= 500 ms) [OK]
SLI-5 shipping match p95   : 2200 ms (SLO <= 2500 ms) [OK]
SLI-5 payment pay p95      : 1200 ms (SLO <= 1500 ms) [OK]
...
```

HTML-отчёт (charts, per-endpoint статистика) сохраняется в `load-test/results/<профиль>_<дата>.html`.

## Допущение по оплате (важно)

`POST /api/payment/pay/:uid` внутри сервиса payment синхронно вызывает внешний
шлюз `https://paypal.com` (см. `PAYMENT_GATEWAY` в payment/payment.py). На стенде
вызов проходит (HTTP 301/200), но занимает 0.5–0.9 с — это определяет нижнюю
границу задержки оплаты (порог SLO-5 = 1500 мс). Если сеть кластера не выпускает
в интернет, payment вернёт 5xx; по соглашению из `robot-shop-sla-slo.md` (п. 4.2)
такой ответ **не считается отказом сессии** — заказ прошёл нашу зону
ответственности. При желании ужесточить — в `locustfile.py` убрать ветку
`elif r.status_code >= 500`.

## Интеграция с мониторингом (SLI → Prometheus → Grafana)

Для постоянного SLI-мониторинга держите «постоянную синтетику» (1–2 пользователя) и экспортер:

```bash
# терминал 1: постоянный фоновый трафик
.venv/bin/locust -f load-test/locustfile.py --host http://10.77.165.155:8080 \
    --headless -u 2 -r 1 --run-time 12h --csv load-test/results/synth --autostart

# терминал 2: экспорт SLI для Prometheus
.venv/bin/python load-test/prometheus_sli_exporter.py --port 9113
```

Добавьте scrape-job в Prometheus (`prometheus-additional-scrape.yml`):

```yaml
- job_name: robot-shop-sli
  static_configs:
    - targets: ['<хост-где-запущен-экспортер>:9113']
```

Метрики `robot_shop_*` используются дашбордом `grafana/robot-shop-slo-dashboard.json`.

## CI-пороги

`locustfile.py` в конце теста выставляет exit code 1, если:
- доля ошибок > 5 %, или
- средний ответ шлюза > 500 мс (SLO-4).

Это позволяет включать smoke/load в пайплайн как гейт.
