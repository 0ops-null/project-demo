# K8s Demo

Infrastructure as Code проект для создания виртуальной инфраструктуры в VMware vSphere, provisioning Kubernetes-кластера и развёртывания demo microservices application **Stan's Robot Shop**.

Проект автоматизирует полный цикл работы с инфраструктурой и приложением: от создания виртуальных машин и настройки Kubernetes до проверки Dockerfiles, сборки контейнерных образов, deployment микросервисов и отправки уведомлений.

В качестве демонстрационного приложения используется [Instana Robot Shop](https://github.com/instana/robot-shop).

## Stack

- **VMware vSphere** — виртуальная инфраструктура.
- **Terraform** — управление инфраструктурой VMware vSphere и Kubernetes/Helm resources.
- **Consul** — хранение Terraform Remote State.
- **Ansible** — provisioning и настройка Kubernetes nodes.
- **Kubernetes** — orchestration контейнеризированных приложений.
- **Cilium** — Kubernetes CNI.
- **Helm** — deployment Kubernetes-приложений.
- **Docker** — контейнеризация микросервисов.
- **Kaniko** — сборка Docker-образов без Docker daemon.
- **Hadolint** — статический анализ Dockerfiles.
- **GitLab CI/CD** — автоматизация pipeline.
- **GitLab Container Registry** — хранение собранных Docker-образов.
- **MinIO** — хранение резервных копий баз данных.
- **Kubernetes CronJobs** — запуск периодических задач резервного копирования баз данных.
- **Telegram Bot API** — уведомления о результатах сборки и выполнения pipeline.

## Architecture overview

```text
                         GitLab Repository
                                |
                                v
                          GitLab CI/CD
                                |
              +-----------------+------------------+
              |                 |                  |
              v                 v                  v
         Terraform           Ansible          Dockerfiles
              |                 |              Validation
              v                 v                  |
         VMware vSphere   Kubernetes Nodes         v
              |                 |                Hadolint
              +-----------------+                  |
                                |                   v
                                |              Kaniko Build
                                |                   |
                                |                   v
                                |          GitLab Container Registry
                                |                   |
                                +-------------------+
                                                    |
                                                    v
                                            Kubernetes Cluster
                                                    |
                                           Helm / Terraform
                                                    |
                                                    v
                                               Robot Shop
                                                    |
                                                    v
                                            Application Tests

        Terraform Remote State                  Database Backups
                 |                                     |
                 v                                     v
               Consul                         Kubernetes CronJobs
                                                       |
                                                       v
                                                     MinIO

                       GitLab CI/CD
                            |
                            v
                     Telegram Notifications
```

## Terraform State and Backups

### Terraform Remote State — Consul

Terraform state хранится в **Consul**, который используется как remote backend.

Consul обеспечивает централизованное хранение Terraform state и позволяет нескольким CI jobs и участникам проекта работать с общей актуальной информацией об инфраструктуре.

Terraform state не хранится в MinIO.

### Database Backups — MinIO

**MinIO** используется как S3-compatible object storage для хранения резервных копий баз данных Kubernetes-приложений.

Создание резервных копий автоматизировано с помощью **Kubernetes CronJobs**. CronJobs запускают backup-задачи по расписанию, а полученные файлы резервных копий сохраняются в MinIO.

Таким образом, в проекте разделены две независимые задачи:

- Consul — хранение Terraform Remote State.
- MinIO — хранение резервных копий баз данных.

Параметры подключения к MinIO передаются через CI/CD variables и Terraform variables, если они требуются соответствующим конфигурациям:

```text
MINIO_ENDPOINT
MINIO_ACCESS_KEY
MINIO_SECRET_KEY
MINIO_BUCKET
```

Секретные значения должны храниться в GitLab CI/CD variables, а не в открытом виде в repository.

## CI/CD Pipeline

GitLab CI/CD реализует автоматизацию инфраструктуры, provisioning Kubernetes nodes, проверки и сборки микросервисов, deployment приложения и тестирования.

### Pipeline stages

```text
Pull
  ↓
Infrastructure Plan
  ↓
Infrastructure Apply
  ↓
Infrastructure Provisioning
  ↓
Dockerfile Validation
  ↓
Build Microservices
  ↓
Build Notifications
  ↓
Application Deployment Plan
  ↓
Application Deployment Apply
  ↓
Application Tests
  ↓
Pipeline Notifications
```

### Pipeline stages description

| Stage | Description |
|---|---|
| `pull` | Синхронизация рабочей директории с Git repository |
| `infra_plan` | Terraform validation и планирование изменений VMware vSphere |
| `infra_apply` | Создание и изменение виртуальной инфраструктуры |
| `infra_provisioning` | Provisioning Kubernetes nodes с помощью Ansible |
| `validate_Dockerfiles` | Проверка наличия Dockerfiles и статический анализ с Hadolint |
| `build_services` | Сборка и публикация Docker-образов микросервисов |
| `build_notify` | Telegram-уведомления о результатах сборки |
| `deploy_app_plan` | Terraform plan для Kubernetes и Helm resources |
| `deploy_app_apply` | Deployment Kubernetes-приложения |
| `test_app` | Проверка доступности приложения |
| `notify` | Итоговые уведомления о результате pipeline |

### Main CI Jobs

| Job | Description |
|---|---|
| `pre_deploy` | Синхронизация рабочей директории с Git |
| `terraform_plan` | Terraform plan для VMware vSphere |
| `terraform_apply` | Создание и изменение инфраструктуры |
| `terraform_destroy` | Удаление виртуальной инфраструктуры |
| `deploy_ansible` | Provisioning Kubernetes nodes |
| `validate` | Проверка наличия Dockerfiles микросервисов |
| `hadolint` | Linting Dockerfiles |
| `build_*` | Сборка и публикация Docker-образов микросервисов |
| `notify_build_success` | Уведомление об успешной сборке образов |
| `notify_build_failure` | Уведомление об ошибке сборки |
| `k8s-app_plan` | Terraform plan Kubernetes и Helm resources |
| `k8s-app_apply` | Deployment Kubernetes-приложения |
| `k8s-app_destroy` | Удаление Kubernetes/Helm resources |
| `tests` | Проверка доступности приложения и HTTP health check |
| `notify_pipeline_success` | Уведомление об успешном завершении pipeline |
| `notify_pipeline_failure` | Уведомление о неудачном завершении pipeline |

Изменения инфраструктуры и deployment приложения выполняются через manual jobs. Проверки Dockerfiles и сборка образов также настроены как manual jobs в текущей конфигурации.

## Infrastructure

Инфраструктура VMware vSphere управляется через Terraform.

Terraform используется для:

- Создания и управления виртуальными машинами.
- Подготовки инфраструктуры и ее управлением для Kubernetes nodes.
- Деплоймента микросервисного приложения в k8s кластер и последеющий провиженинг инфраструктуры
- Планирования изменений через `terraform plan`.
- Применения изменений через `terraform apply`.
- Удаления ресурсов через `terraform destroy`.

Terraform state хранится удалённо в Consul. Это позволяет использовать общее состояние инфраструктуры при выполнении Terraform из CI/CD.

## Ansible Provisioning

Для настройки Kubernetes nodes используется Ansible.

Provisioning запускается через CI job `deploy_ansible`.

Пример команды:

```bash
ansible-playbook \
  -i inventory.yml \
  playbook.yml \
  --vault-password-file ./vault_pass.txt
```

Inventory содержит группы Kubernetes nodes:

- `k8s_masters`
- `k8s_workers`

Для защиты чувствительных данных используется Ansible Vault.

## Dockerfiles Validation

Перед сборкой Docker-образов предусмотрены два этапа проверки.

### Dockerfile validation

Job `validate` проверяет наличие Dockerfile для каждого компонента Robot Shop:

```text
mongo
catalogue
user
cart
mysql
shipping
ratings
payment
dispatch
web
fluentd
load-gen
```

Если один из Dockerfiles отсутствует, job завершается с ошибкой.

### Hadolint

Для статического анализа Dockerfiles используется [Hadolint](https://github.com/hadolint/hadolint).

Проверка выполняется для Dockerfiles в repository Robot Shop:

```bash
find robot-shop -name "Dockerfile" -type f -print0 |
while IFS= read -r -d '' file; do
    hadolint "$file"
done
```

Hadolint помогает выявлять потенциальные проблемы и несоответствия рекомендациям по написанию Dockerfiles до начала сборки образов.

## Build Microservices

Для сборки Docker-образов используется [Kaniko](https://github.com/GoogleContainerTools/kaniko).

Kaniko собирает контейнерные образы без Docker daemon. Для каждого микросервиса запускается отдельный CI job на основе общего шаблона `.build_template`.

Собираются 12 образов:

| Microservice | Image |
|---|---|
| MongoDB | `rs-mongodb` |
| Catalogue | `rs-catalogue` |
| User | `rs-user` |
| Cart | `rs-cart` |
| MySQL | `rs-mysql-db` |
| Shipping | `rs-shipping` |
| Ratings | `rs-ratings` |
| Payment | `rs-payment` |
| Dispatch | `rs-dispatch` |
| Web | `rs-web` |
| Fluentd | `rs-fluentd` |
| Load Generator | `rs-load-gen` |

### Image tagging and registry

Каждый образ получает tag на основе короткого Git commit SHA:

```text
$CI_REGISTRY_IMAGE/rs-catalogue:$CI_COMMIT_SHORT_SHA
```

Пример команды сборки:

```bash
/kaniko/executor \
  --context "$CONTEXT_DIR" \
  --dockerfile "$CONTEXT_DIR/Dockerfile" \
  --destination "$CI_REGISTRY_IMAGE/$IMAGE:$CI_COMMIT_SHORT_SHA" \
  --cache=true \
  --cache-repo="$CI_REGISTRY_IMAGE/cache/$IMAGE"
```

Собранные образы публикуются в **GitLab Container Registry**. Для авторизации используются GitLab CI/CD variables.

Для сборки `web` image дополнительно передаётся build argument `INSTANA_AGENT_KEY`.

### Build notifications

После выполнения сборки предусмотрены Telegram-уведомления:

- `notify_build_success` — сообщает об успешной сборке и публикации всех 12 образов.
- `notify_build_failure` — сообщает об ошибке сборки одного или нескольких образов.

В уведомления включаются project name, branch, commit SHA, registry и ссылка на pipeline.

## Application Deployment

Для deployment используется [Instana Robot Shop](https://github.com/instana/robot-shop).

Helm chart приложения находится в:

```text
robot-shop/K8s/helm
```

Исходный repository Robot Shop используется как источник Dockerfiles и Helm chart.

Kubernetes resources и Helm releases управляются через Terraform из директории `k8s`.

Основные компоненты:

- Cilium — Container Network Interface.
- Metrics Server.
- Robot Shop microservices.
- Kubernetes Service для web frontend.

### Existing Helm releases

Перед Terraform plan проверяется наличие Helm releases `metrics-server` и `cilium`.

Если release уже существует в Helm, но отсутствует в Terraform state, выполняется импорт:

```bash
terraform import helm_release.metrics_server kube-system/metrics-server

terraform import helm_release.cilium kube-system/cilium
```

Если release уже присутствует в Terraform state, импорт пропускается. Если release отсутствует и в Helm, и в Terraform state, Terraform сможет создать его при apply.

Такая проверка помогает согласовать Terraform state с уже установленными Helm releases.

## Database Backups

Резервное копирование баз данных организовано отдельно от Terraform state.

Kubernetes CronJobs запускают backup-задачи по расписанию. Результаты резервного копирования сохраняются в MinIO — S3-compatible object storage.

Общая схема:

```text
Kubernetes CronJob
        |
        v
Database Backup Job
        |
        v
Database Dump / Backup File
        |
        v
MinIO Object Storage
```

MinIO предназначен для хранения backup-файлов баз данных.

## Application Tests

После deployment предусмотрен CI job `tests`.

Проверка выполняется через Kubernetes Service `web` в namespace `otus`.

Получение адреса приложения:

```bash
URL=$(kubectl get svc web -n otus \
  -o jsonpath='{.status.loadBalancer.ingress[0].ip}:{.spec.ports[0].port}')
```

Проверка доступности:

```bash
curl --fail --silent --show-error \
  --max-time 10 \
  "http://$URL"
```

Дополнительно проверяется HTTP response code:

```bash
HTTP_CODE=$(curl \
  --silent \
  --show-error \
  --output /dev/null \
  --write-out "%{http_code}" \
  --max-time 10 \
  "http://$URL")
```

Deployment считается успешным с точки зрения health check, если приложение возвращает:

```text
HTTP 200
```

При получении другого HTTP status job завершается с ошибкой.

Для диагностики Kubernetes workloads используются:

```bash
kubectl get pods -n otus -o wide

kubectl get pods -n monitoring -o wide
```

Для запуска тестовой нагрузки предусмотрен manifest:

```bash
kubectl apply -f K8s/load-deployment.yaml -n otus
```

## Pipeline Notifications

Для уведомлений используется Telegram Bot API.

`after_script` отправляет уведомления о статусе отдельных jobs. Дополнительно предусмотрены jobs для итогового результата pipeline:

- `notify_pipeline_success` — pipeline завершился успешно.
- `notify_pipeline_failure` — pipeline завершился с ошибкой.

Уведомления содержат название проекта, branch, commit, статус, ссылки на pipeline и job.

Ошибки отправки Telegram notifications не должны блокировать выполнение основной CI/CD задачи.

## Destroy

Для удаления ресурсов предусмотрены manual jobs:

```text
k8s-app_destroy
terraform_destroy
```

- `k8s-app_destroy` удаляет Kubernetes/Helm resources, управляемые Terraform из директории `k8s`.
- `terraform_destroy` удаляет виртуальную инфраструктуру VMware vSphere.

> ⚠️ Перед запуском destroy jobs необходимо проверить Terraform plan и state. Обе операции выполняют `terraform destroy -auto-approve` и могут привести к удалению ресурсов.

## Security Notes

- Секреты GitLab Registry, MinIO и Telegram должны храниться в GitLab CI/CD variables.
- Для чувствительных данных Ansible используется Ansible Vault.
- Terraform state хранится в Consul, а не в Git repository или MinIO.
- MinIO используется для резервных копий баз данных.
- Перед выполнением destructive Terraform jobs необходимо проверять целевые ресурсы и актуальность state.
