# Kubernetes Infrastructure

Terraform-проект для управления Kubernetes-инфраструктурой и
развёртывания demo-приложения **Instana Robot Shop** через Helm.

Репозиторий описывает сетевой слой Kubernetes, приложение, мониторинг и
сбор логов, метрики для HPA, persistent storage, ResourceQuota, Grafana
dashboard и конфигурацию резервного копирования баз данных.

## Содержание

-   [Архитектура и компоненты](#архитектура-и-компоненты)
-   [Структура проекта](#структура-проекта)
-   [Предварительные требования](#предварительные-требования)
-   [Terraform и backend](#terraform-и-backend)
-   [Развёртывание](#развёртывание)
-   [Проверка Kubernetes](#проверка-kubernetes)
-   [Доступ к приложениям](#доступ-к-приложениям)
-   [Обслуживание и удаление](#обслуживание-и-удаление)
-   [Важные замечания](#важные-замечания)
-   [Ссылки](#ссылки)

## Архитектура и компоненты

### Cilium

**Cilium** используется в качестве CNI (Container Network Interface)
кластера. Установка Cilium выполняется через Helm и является
зависимостью для остальных основных компонентов, которым требуется
сетевое взаимодействие внутри кластера.

Файл конфигурации: `cilium.tf`.

### Instana Robot Shop

**Instana Robot Shop** --- демонстрационное микросервисное приложение.

Исходный проект:
[instana/robot-shop](https://github.com/instana/robot-shop).

Helm chart приложения подготавливается CI pipeline и должен находиться
по относительному пути:

``` text
robot-shop/K8s/helm
```

Terraform устанавливает chart из локальной директории. Namespace
приложения задаётся переменными Terraform; в текущем окружении
используется `otus`.

Для Redis в конфигурации Helm передаётся StorageClass
`robot-shop-local`. Для web Service задаётся IP-адрес LoadBalancer через
переменную `robot_shop_load_balancer_ip`.

### Monitoring: Prometheus и Grafana

Monitoring stack устанавливается Helm chart `kube-prometheus-stack` из
репозитория Prometheus Community.

В `monitoring-values.yaml` включены:

-   Grafana;
-   Prometheus;
-   Alertmanager;
-   kube-state-metrics;
-   node-exporter.

Grafana публикуется через Service типа `LoadBalancer`. В текущем
values-файле задан адрес `10.77.165.150`.

В Grafana дополнительно настраивается Loki datasource с адресом:

``` text
http://loki.monitoring.svc.cluster.local:3100
```

Основные настройки находятся в `monitoring-values.yaml`.

### Loki и Promtail

Для централизованного сбора и просмотра логов используются **Loki** и
**Promtail**.

-   Loki устанавливается в namespace `monitoring` в режиме
    `SingleBinary`.
-   Для Loki включено persistent storage размером `10Gi` с StorageClass
    `robot-shop-local`.
-   Хранилище Loki настроено на `filesystem`.
-   Promtail собирает логи Kubernetes и отправляет их в Loki по адресу:

``` text
http://loki.monitoring.svc.cluster.local:3100/loki/api/v1/push
```

Для Loki отключена встроенная авторизация (`auth_enabled = false`).
Учитывайте это при настройке сетевого доступа и политик безопасности.

### Grafana dashboard для Kubernetes logs

Terraform создаёт ConfigMap `monitoring-grafana-dashboards` в namespace
`monitoring`. В ConfigMap помещается JSON-файл:

``` text
kubernetes-logs-from-loki_rev1.json
```

Monitoring chart настраивает Grafana dashboard provider на использование
этой ConfigMap. Дашборд предназначен для просмотра Kubernetes-логов из
Loki.

Связанные файлы:

-   `grafana-dashboard.tf`
-   `kubernetes-logs-from-loki_rev1.json`
-   `monitoring-values.yaml`

### Metrics Server и HPA

Metrics Server устанавливается через Helm chart в namespace
`kube-system`. Он предоставляет метрики CPU и памяти, необходимые, в
частности, для Horizontal Pod Autoscaler.

В конфигурации Metrics Server используются аргументы
`--kubelet-insecure-tls` и `--kubelet-preferred-address-types`. Параметр
`--kubelet-insecure-tls` отключает проверку сертификата kubelet;
учитывайте это как компромисс безопасности.

Terraform создаёт HPA для workloads, перечисленных в переменной
`hpa_workloads`:

-   минимальное количество реплик: `1`;
-   максимальное количество реплик: `10`;
-   целевая средняя загрузка CPU: `40%`.

HPA настраивается для Deployment в namespace приложения.

### Longhorn и persistent storage

Longhorn устанавливается Helm chart версии `1.12.2` из официального
репозитория Longhorn. Namespace установки --- `longhorn-system`.

Установка Longhorn зависит от Cilium.

Файлы, относящиеся к storage:

-   `longhorn.tf` --- установка Longhorn;
-   `storage.tf` --- Kubernetes storage resources.

В конфигурации Loki persistent volume использует StorageClass
`robot-shop-local`, размер PVC --- `10Gi`; для persistence заданы
`whenDeleted = Retain` и `whenScaled = Retain`.

Фактические параметры StorageClass, PV и PVC приложения определяются
конфигурацией `storage.tf`.

### ResourceQuota

`quota.tf` содержит Kubernetes ResourceQuota для ограничения потребления
ресурсов namespace. Конкретные лимиты задаются непосредственно в
Terraform-конфигурации.

### Database backups

`database-backups.tf` содержит Terraform-ресурсы, относящиеся к
резервному копированию баз данных.

Подробный состав backup-механизма, расписание, место хранения и политика
хранения копий определяются этой конфигурацией. Перед эксплуатацией
проверьте эти параметры непосредственно в файле и убедитесь, что
резервные копии доступны для восстановления.

## Структура проекта

``` text
k8s/
├── backend.tf                         # Terraform backend (Consul)
├── cilium.tf                          # Установка Cilium CNI
├── database-backups.tf                # Ресурсы резервного копирования БД
├── grafana-dashboard.tf               # ConfigMap с Grafana dashboard
├── kubernetes-logs-from-loki_rev1.json # JSON Grafana dashboard для Loki
├── longhorn.tf                        # Установка Longhorn через Helm
├── main.tf                            # Robot Shop, monitoring, Loki, Promtail,
│                                      # Metrics Server и HPA
├── monitoring-values.yaml             # Values для kube-prometheus-stack
├── outputs.tf                         # Terraform outputs
├── provider.tf                        # Kubernetes и Helm providers
├── quota.tf                            # Kubernetes ResourceQuota
├── storage.tf                          # Persistent storage resources
├── variables.tf                       # Terraform variables
├── versions.tf                         # Версии Terraform и providers
└── README.md                           # Документация проекта
```

## Предварительные требования

Перед запуском Terraform необходимы:

-   Terraform версии, соответствующей ограничению в `versions.tf`;
-   доступ к Kubernetes API целевого кластера;
-   настроенный Kubernetes context и доступные credentials для
    Kubernetes provider;
-   установленный `kubectl`;
-   доступ к Helm chart repositories;
-   подготовленный CI pipeline каталог `../robot-shop/K8s/helm`
    относительно директории `k8s`;
-   доступность Consul по адресу, указанному в `backend.tf`;
-   настроенные значения обязательных Terraform variables.

Проверьте текущий Kubernetes context:

``` bash
kubectl config current-context
kubectl cluster-info
kubectl get nodes -o wide
```

Проверьте наличие Helm chart Robot Shop:

``` bash
test -f ../robot-shop/K8s/helm/Chart.yaml && echo "Robot Shop Helm chart found"
```

## Terraform и backend

Для хранения Terraform state используется **Consul backend**.

Текущая конфигурация `backend.tf`:

  Параметр     Значение
  ------------ ----------------------
  Backend      `consul`
  Address      `10.77.165.76:8500`
  Scheme       `http`
  State path   `terraform/k8s/prod`
  Locking      Включён (`true`)

Terraform state хранится в Consul по пути `terraform/k8s/prod`.
Блокировка state включена, чтобы снизить риск одновременного изменения
инфраструктуры несколькими запусками Terraform.

**Важно:** backend использует HTTP. Если трафик проходит через
недоверенную сеть, следует предусмотреть защищённое соединение и
соответствующую аутентификацию/сетевые ограничения. Не запускайте
параллельные операции над одним state в обход механизма блокировки.

## Развёртывание

Команды выполняются из каталога `k8s/`.

### 1. Подготовка переменных

Переменные описаны в `variables.tf`. Перед запуском изучите их типы,
значения по умолчанию и обязательность.

При необходимости создайте `terraform.tfvars` или передавайте значения
через переменные окружения/CI pipeline. Не добавляйте секреты в Git.

### 2. Инициализация Terraform

``` bash
terraform init
```

При изменении backend-конфигурации может потребоваться повторная
инициализация с миграцией state. Не используйте `-reconfigure` или
`-migrate-state`, не проверив текущее расположение state и план
миграции.

### 3. Форматирование и валидация

``` bash
terraform fmt -check -recursive
terraform validate
```

### 4. Просмотр изменений

``` bash
terraform plan
```

Перед применением внимательно проверьте план, особенно операции удаления
или пересоздания ресурсов, связанных с persistent storage и резервными
копиями.

### 5. Применение конфигурации

``` bash
terraform apply
```

Для CI/CD рекомендуется сохранять и применять проверенный plan-файл в
рамках одного контролируемого pipeline, соблюдая правила работы с
Terraform state.

## Проверка Kubernetes

### Состояние кластера

``` bash
kubectl get nodes -o wide
kubectl get pods -A -o wide
```

### Robot Shop

Namespace приложения задаётся переменной `namespace_name`. В текущем
окружении это `otus`.

``` bash
kubectl get pods -n otus -o wide
kubectl get deployments -n otus
kubectl get svc -n otus
kubectl get hpa -n otus
```

### Monitoring

``` bash
kubectl get pods -n monitoring -o wide
kubectl get svc -n monitoring
kubectl get configmap monitoring-grafana-dashboards -n monitoring
```

### Metrics Server и метрики

``` bash
kubectl get pods -n kube-system
kubectl top nodes
kubectl top pods -A
```

Если `kubectl top` не возвращает метрики, проверьте состояние Metrics
Server и доступность kubelet metrics endpoint.

### Loki и Promtail

``` bash
kubectl get pods -n monitoring
kubectl get svc loki -n monitoring
kubectl logs -n monitoring -l app.kubernetes.io/name=promtail --tail=100
```

Имена labels у Pod могут зависеть от версии Helm chart. При
необходимости сначала найдите фактические labels:

``` bash
kubectl get pods -n monitoring --show-labels
```

### Longhorn и storage

``` bash
kubectl get pods -n longhorn-system
kubectl get storageclass
kubectl get pv
kubectl get pvc -A
```

### ResourceQuota

``` bash
kubectl get resourcequota -A
kubectl describe resourcequota -n otus
```

## Доступ к приложениям

### Robot Shop

В Helm release приложения для Service `web` задаётся IP LoadBalancer
через Terraform variable `robot_shop_load_balancer_ip`.

Проверить назначенный адрес и тип Service:

``` bash
kubectl get svc web -n otus -o wide
kubectl describe svc web -n otus
```

Откройте приложение по адресу, соответствующему фактическому IP и портам
Service в вашей среде.

### Grafana

В `monitoring-values.yaml` для Grafana задан Service типа `LoadBalancer`
с IP:

``` text
10.77.165.150
```

Проверить фактический адрес и порты:

``` bash
kubectl get svc -n monitoring
kubectl get svc -n monitoring -o wide
```

В Grafana должен быть настроен дополнительный datasource Loki. Dashboard
Kubernetes Logs from Loki поставляется через ConfigMap
`monitoring-grafana-dashboards`.

## Обслуживание и удаление

Перед изменением инфраструктуры:

1.  Проверьте актуальность Terraform state и доступность Consul.
2.  Выполните `terraform plan`.
3.  Проверьте изменения для Persistent Volumes, PVC, StorageClass и
    backup resources.
4.  Убедитесь, что необходимые резервные копии существуют и доступны для
    восстановления.

Для удаления Terraform-managed ресурсов:

``` bash
terraform destroy
```

**Предупреждение:** `terraform destroy` может удалить Kubernetes
resources и повлиять на доступность приложения, мониторинга и хранимых
данных. Параметры `Retain` у отдельных компонентов не следует считать
гарантией сохранности всех данных при любом сценарии удаления. До
выполнения destroy проверьте reclaim policy PV, настройки Longhorn и
поведение backup resources.

## Важные замечания

-   Robot Shop Helm chart должен быть подготовлен CI pipeline до запуска
    Terraform.
-   Terraform state хранится в Consul; доступность backend необходима
    для штатной работы с конфигурацией.
-   HPA зависит от Metrics Server и наличия корректных CPU requests у
    контейнеров целевых workloads.
-   Loki использует filesystem storage и один экземпляр SingleBinary;
    это конфигурация без встроенной отказоустойчивости Loki.
-   Для Loki отключена авторизация. Ограничивайте сетевой доступ к
    сервису.
-   Metrics Server настроен с `--kubelet-insecure-tls`; это ослабляет
    проверку TLS-сертификатов kubelet.
-   Не храните секреты, kubeconfig, Terraform state, plan-файлы и
    чувствительные значения в публичном репозитории.
-   Перед удалением или изменением storage resources проверяйте
    последствия для persistent data и резервных копий.

## Ссылки

-   [Instana Robot Shop](https://github.com/instana/robot-shop)
-   [Terraform
    Documentation](https://developer.hashicorp.com/terraform/docs)
-   [Terraform Consul
    Backend](https://developer.hashicorp.com/terraform/language/backend/consul)
-   [Kubernetes Documentation](https://kubernetes.io/docs/)
-   [Helm Documentation](https://helm.sh/docs/)
-   [Cilium Documentation](https://docs.cilium.io/)
-   [Longhorn Documentation](https://longhorn.io/docs/)
-   [Prometheus Community Helm
    Charts](https://github.com/prometheus-community/helm-charts)
-   [Grafana Documentation](https://grafana.com/docs/)
-   [Grafana Loki Documentation](https://grafana.com/docs/loki/latest/)
-   [Metrics Server](https://github.com/kubernetes-sigs/metrics-server)
