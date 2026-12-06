FROM python:3.13-slim-bookworm

ARG TERRAFORM_VERSION=1.17.2
ARG AWSCLI_VERSION=2.42.1
ARG TFLINT_VERSION=0.66.0
ARG ANSIBLE_CORE_VERSION=2.22.0
ARG ANSIBLE_LINT_VERSION=26.11.0
ARG BOTO3_VERSION=1.44.9
# Session Manager plugin: "latest" or a pinned version such as 1.2.707.0
ARG SSM_PLUGIN_VERSION=latest
# For the apple users
ARG TARGETARCH

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
    ca-certificates curl unzip git openssh-client jq make less groff \
    && rm -rf /var/lib/apt/lists/*

#------- Terraform ----------
RUN set -eux; \
    cd /tmp; \
    curl -fsSLO "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_${TARGETARCH}.zip"; \
    curl -fsSLO "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_SHA256SUMS"; \
    grep "linux_${TARGETARCH}.zip" "terraform_${TERRAFORM_VERSION}_SHA256SUMS" | sha256sum -c -; \
    unzip -o "terraform_${TERRAFORM_VERSION}_linux_${TARGETARCH}.zip" terraform -d /usr/local/bin; \
    rm -f /tmp/terraform_*; \
    terraform -version

# ---------- tflint ----------
RUN set -eux; \
    cd /tmp; \
    curl -fsSLO "https://github.com/terraform-linters/tflint/releases/download/v${TFLINT_VERSION}/tflint_linux_${TARGETARCH}.zip"; \
    unzip -o "tflint_linux_${TARGETARCH}.zip" tflint -d /usr/local/bin; \
    rm -f /tmp/tflint_*; \
    tflint --version

# ---------- AWS CLI ----------
RUN set -eux; \
    case "${TARGETARCH}" in \
    amd64) AWS_ARCH=x86_64 ;; \
    arm64) AWS_ARCH=aarch64 ;; \
    *) echo "Unsupported arch: ${TARGETARCH}"; exit 1 ;; \
    esac; \
    cd /tmp; \
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${AWS_ARCH}-${AWSCLI_VERSION}.zip" -o awscliv2.zip; \
    unzip -q awscliv2.zip; \
    ./aws/install; \
    rm -rf /tmp/aws /tmp/awscliv2.zip; \
    aws --version

# ---------- Session Manager plugin ----------
# aws ssm start-session and Ansible's aws_ssm connection shell out to this
# binary; aws-cli alone cannot open a session.
RUN set -eux; \
    case "${TARGETARCH}" in \
    amd64) SSM_ARCH=ubuntu_64bit ;; \
    arm64) SSM_ARCH=ubuntu_arm64 ;; \
    *) echo "Unsupported arch: ${TARGETARCH}"; exit 1 ;; \
    esac; \
    cd /tmp; \
    curl -fsSL "https://s3.amazonaws.com/session-manager-downloads/plugin/${SSM_PLUGIN_VERSION}/${SSM_ARCH}/session-manager-plugin.deb" -o ssm-plugin.deb; \
    dpkg -i ssm-plugin.deb; \
    rm -f ssm-plugin.deb; \
    session-manager-plugin --version

# ---------- Ansible + AWS SDK for Python ----------
RUN pip install --no-cache-dir \
    "ansible-core==${ANSIBLE_CORE_VERSION}" \
    "ansible-lint==${ANSIBLE_LINT_VERSION}" \
    "boto3==${BOTO3_VERSION}" \
    botocore

# Collections installed system-wide so the non-root user can use them.
# community.aws holds the aws_ssm connection plugin.
ENV ANSIBLE_COLLECTIONS_PATH=/usr/share/ansible/collections
RUN ansible-galaxy collection install -p /usr/share/ansible/collections \
    amazon.aws community.aws community.general ansible.posix

# ---------- Non-root user ----------
RUN useradd --create-home --shell /bin/bash iac \
    && mkdir -p /work \
    && chown iac:iac /work

ENV ANSIBLE_FORCE_COLOR=1 \
    TF_PLUGIN_CACHE_DIR=/home/iac/.terraform.d/plugin-cache

USER iac
RUN mkdir -p /home/iac/.terraform.d/plugin-cache
WORKDIR /work

CMD ["/bin/bash"]
