FROM ubuntu:25.04

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=Europe/Minsk

RUN apt-get update && \
    apt-get dist-upgrade -y && \
    apt-get install -y \
        unzip tar python3 python3-venv build-essential python3-pip \
        libffi-dev libssl-dev sudo git jq yq curl locales vim \
        sshpass tzdata && \
    rm -rf /var/lib/apt/lists/* && \
    dpkg-reconfigure -f noninteractive tzdata && \
    locale-gen ru_RU.UTF-8 && \
    update-locale LANG=ru_RU.UTF-8

# -------------------------
# Настройка GOVC и PATH для gitlab-runner экзекьютора
# -------------------------
ENV GOVC_INSECURE=1

ENV PATH="/root/.local/bin:/root/ansible-venv/bin:${PATH}"

RUN mkdir -p /root/.local/bin && \
    mkdir -p /root/.terraform.d/plugins

WORKDIR /root

# -------------------------
# Настройка Git пользователя
# -------------------------
RUN git config --global user.email "shpakouski@ntec.by" && \
    git config --global user.name "Andrey DevSexOps"


# -------------------------
# Копирование архивов
# -------------------------
COPY terraform_1.17.3_linux_amd64.zip .
COPY terraform-provider-vsphere_2.15.2_linux_amd64.zip .
COPY go1.27.5.linux-amd64.tar.gz .
COPY govc_Linux_x86_64.tar.gz .
COPY yq_linux_amd64.tar.gz .
COPY terraform-provider-kubernetes_3.6.0_linux_amd64.zip .
COPY terraform-provider-helm_3.3.0_linux_amd64.zip .

RUN ls -lh /

# -------------------------
# Установка Terraform v1.17.3
# -------------------------
RUN unzip -o terraform_1.17.3_linux_amd64.zip terraform && \
    mv terraform /root/.local/bin/ && \
    terraform -v

# -------------------------
# Установка провайдера vSphere v2.15.2
# -------------------------
RUN unzip -o terraform-provider-vsphere_2.15.2_linux_amd64.zip terraform-provider-vsphere_v2.15.2 && \
    chmod +x terraform-provider-vsphere_v2.15.2 && \
    mkdir -p /root/.terraform.d/plugins/registry.terraform.io/vmware/vsphere/2.15.2/linux_amd64 && \
    mv terraform-provider-vsphere_v2.15.2 /root/.terraform.d/plugins/registry.terraform.io/vmware/vsphere/2.15.2/linux_amd64/

# -------------------------
# Установка Go v1.27.5
# -------------------------
RUN rm -rf /usr/local/go && \
    tar -C /usr/local -xzf go1.27.5.linux-amd64.tar.gz && \
    ln -sf /usr/local/go/bin/go /usr/local/bin/go && \
    go version

ENV GOPATH=/root/go
ENV PATH=/usr/local/go/bin:$GOPATH/bin:$PATH

# -------------------------
# Установка govc v0.56.2
# -------------------------
RUN tar -xzf govc_Linux_x86_64.tar.gz govc && \
    chmod +x govc && \
    mv govc /root/.local/bin/ && \
    govc version

# -------------------------
# Установка Ansible latest и коллекций
# -------------------------
RUN python3 -m venv /root/ansible-venv && \
    /root/ansible-venv/bin/pip install --upgrade pip wheel setuptools && \
    /root/ansible-venv/bin/pip install ansible paramiko pexpect pyvmomi passlib && \
    ANSIBLE_GALAXY_SERVER_TIMEOUT=120 \
    ANSIBLE_GALAXY_TIMEOUT=120 \
    /root/ansible-venv/bin/ansible-galaxy collection install \
      ansible.netcommon cisco.ios community.network blumleon.vrp community.zabbix community.general

# -------------------------
# Установка yq v4.54.3
# -------------------------
RUN tar -xzf yq_linux_amd64.tar.gz && \
    mv yq_linux_amd64 /usr/local/bin/yq && \
    chmod +x /usr/local/bin/yq && \
    yq --version

# -------------------------
# Проверка версий всех инструментов
# -------------------------
RUN terraform -v && \
    go version && \
    govc version && \
    yq --version && \
    ansible --version

# -------------------------
# helm
# -------------------------
RUN curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash \
    && helm version

# -------------------------
# kubectl
# -------------------------
RUN curl -LO "https://dl.k8s.io/release/$(curl -LS https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" \
    && chmod +x kubectl \
    && mv kubectl /usr/local/bin/kubectl \
    && kubectl version --client

# -------------------------
# Установка провайдера Kubernetes v3.6.0
# -------------------------
RUN unzip -o terraform-provider-kubernetes_3.6.0_linux_amd64.zip terraform-provider-kubernetes_v3.6.0_x5 && \
    chmod +x terraform-provider-kubernetes_v3.6.0_x5 && \
    mkdir -p /root/.terraform.d/plugins/registry.terraform.io/hashicorp/kubernetes/3.6.0/linux_amd64 && \
    mv terraform-provider-kubernetes_v3.6.0_x5 /root/.terraform.d/plugins/registry.terraform.io/hashicorp/kubernetes/3.6.0/linux_amd64/

# -------------------------
# Установка провайдера Helm v3.3.0
# -------------------------
RUN unzip -o terraform-provider-helm_3.3.0_linux_amd64.zip terraform-provider-helm_v3.3.0_x5 && \
    chmod +x terraform-provider-helm_v3.3.0_x5 && \
    mkdir -p /root/.terraform.d/plugins/registry.terraform.io/hashicorp/helm/3.3.0/linux_amd64 && \
    mv terraform-provider-helm_v3.3.0_x5 /root/.terraform.d/plugins/registry.terraform.io/hashicorp/helm/3.3.0/linux_amd64/
