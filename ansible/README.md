# Ansible Provisioning

Ansible playbook для подготовки виртуальных машин и развёртывания Kubernetes-кластера.

Playbook выполняет provisioning в несколько этапов:

```text
SSH configuration
      ↓
System preparation
      ↓
Container repository
      ↓
Kubernetes cluster
```

## Roles

| Role | Назначение |
|---|---|
| `ssh_known_hosts_update` | Обновление SSH known hosts для целевых машин |
| `update_packages` | Обновление пакетов операционной системы |
| `hostinfo` | Сбор и вывод информации о хостах |
| `docker` | Добавление официального Docker repository для получения container packages/images |
| `k8s` | Установка и настройка Kubernetes-кластера |

## Playbook flow

### 1. SSH

Первый play запускает:

```yaml
ssh_known_hosts_update
```

Для хостов с заданным `ansible_host` обновляется SSH known hosts.

Хосты без `ansible_host` исключаются из выполнения.

### 2. System preparation

Второй play выполняет базовую подготовку серверов:

```text
update_packages
hostinfo
docker
```

Перед выполнением roles собираются Ansible facts.

Role `docker` **не устанавливает Docker**. Она добавляет официальный Docker repository, необходимый для последующего получения необходимых container packages/images.

### 3. Kubernetes

Последний play:

```yaml
- name: Deploy Kubernetes cluster
  hosts: all
  become: true
  roles:
    - k8s
```

разворачивает и настраивает Kubernetes-кластер на подготовленных машинах.

## Target hosts

По умолчанию playbook выполняется на всех хостах:

```bash
ansible-playbook -i inventory.yml playbook.yml
```

Для запуска на конкретном хосте:

```bash
ansible-playbook \
  -i inventory.yml \
  playbook.yml \
  -e "target_ip=<IP>"
```

`target_ip` ограничивает выполнение первых двух play указанным хостом.

## Requirements

Для запуска необходимы:

- Ansible
- inventory с параметром `ansible_host`
- SSH-доступ к серверам
- права `sudo`
- настроенный Ansible Vault, если он используется