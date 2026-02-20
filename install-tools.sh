#!/usr/bin/env bash
set -euo pipefail

###############################################################################
# Multi-Distro DevOps Tool Installation Script
#
# Installs a comprehensive set of DevOps/cloud tools in unattended mode.
# Supports Debian/Ubuntu and RHEL/CentOS/Fedora.
#
# Usage:
#   sudo ./install-tools.sh              # Install missing tools only
#   sudo ./install-tools.sh --upgrade    # Reinstall/upgrade all tools
###############################################################################

export DEBIAN_FRONTEND=noninteractive

# ---------------------------------------------------------------------------
# Parse arguments
# ---------------------------------------------------------------------------
FORCE_UPGRADE=0
for arg in "$@"; do
    case "$arg" in
        --upgrade) FORCE_UPGRADE=1 ;;
        --help|-h)
            echo "Usage: $0 [--upgrade]"
            echo "  --upgrade   Force reinstall/upgrade of all tools"
            exit 0
            ;;
    esac
done

# ---------------------------------------------------------------------------
# Color / log helpers
# ---------------------------------------------------------------------------
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

info()  { printf "${GREEN}[INFO]${NC}  %s\n" "$*"; }
warn()  { printf "${YELLOW}[WARN]${NC}  %s\n" "$*"; }
error() { printf "${RED}[ERROR]${NC} %s\n" "$*"; }

command_exists() { command -v "$1" &>/dev/null; }

# Check if a tool is already installed (by binary name).
# Returns 0 (skip) when installed and not in upgrade mode.
# Returns 1 (proceed with install) otherwise.
already_installed() {
    local cmd="$1" label="${2:-$1}"
    if [[ "$FORCE_UPGRADE" == "1" ]]; then
        return 1
    fi
    if command_exists "$cmd"; then
        info "${label} is already installed — skipping. Use --upgrade to force update."
        return 0
    fi
    return 1
}

# Check if an npm global package is already installed.
# Returns 0 (skip) when installed and not in upgrade mode.
# Returns 1 (proceed with install) otherwise.
npm_pkg_installed() {
    local pkg="$1" label="${2:-$1}"
    if [[ "$FORCE_UPGRADE" == "1" ]]; then
        return 1
    fi
    if npm list -g "$pkg" &>/dev/null; then
        info "${label} is already installed — skipping. Use --upgrade to force update."
        return 0
    fi
    return 1
}

# Wrapper that runs an install function in a subshell so set -e works
# correctly even when called with || (which normally disables set -e).
# Status tracking is done here in the parent shell, not inside the function.
# Exit codes: 0 = success, 2 = skipped (missing prerequisite), other = failed.
# Usage: run_install install_foo "foo"
run_install() {
    local func="$1" tool_name="$2" rc=0
    (set -e; "$func") || rc=$?
    case $rc in
        0) record_ok "$tool_name" ;;
        2) record_skipped "$tool_name" ;;
        *) record_failed "$tool_name" ;;
    esac
}

# ---------------------------------------------------------------------------
# Summary tracking
# ---------------------------------------------------------------------------
declare -A TOOL_STATUS

record_ok()      { TOOL_STATUS["$1"]="OK"; }
record_skipped() { TOOL_STATUS["$1"]="SKIPPED"; }
record_failed()  { TOOL_STATUS["$1"]="FAILED"; }

# ---------------------------------------------------------------------------
# Root / sudo check
# ---------------------------------------------------------------------------
if [[ $EUID -ne 0 ]]; then
    error "This script must be run as root (or via sudo)."
    exit 1
fi

# Capture the real (non-root) user when run via sudo
REAL_USER="${SUDO_USER:-$USER}"

# ---------------------------------------------------------------------------
# OS detection
# ---------------------------------------------------------------------------
if [[ -f /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
else
    error "Cannot detect OS — /etc/os-release not found."
    exit 1
fi

DISTRO_FAMILY=""
PKG_MGR=""

case "${ID:-}${ID_LIKE:-}" in
    *debian*|*ubuntu*)
        DISTRO_FAMILY="debian"
        PKG_MGR="apt-get"
        ;;
    *rhel*|*centos*|*fedora*)
        DISTRO_FAMILY="rhel"
        if command_exists dnf; then
            PKG_MGR="dnf"
        else
            PKG_MGR="yum"
        fi
        ;;
    *)
        error "Unsupported distro: ${ID:-unknown} (ID_LIKE=${ID_LIKE:-none})"
        exit 1
        ;;
esac

info "Detected distro family: ${DISTRO_FAMILY} (${ID} ${VERSION_ID:-})"
info "Package manager: ${PKG_MGR}"
if [[ "$FORCE_UPGRADE" == "1" ]]; then
    info "Upgrade mode: ON — all tools will be reinstalled/upgraded."
fi

# ---------------------------------------------------------------------------
# Architecture detection
# ---------------------------------------------------------------------------
ARCH="$(uname -m)"
case "$ARCH" in
    x86_64)  ARCH_ALT="amd64" ;;
    aarch64) ARCH_ALT="arm64" ;;
    *)
        warn "Unusual architecture: ${ARCH} — some binary downloads may fail."
        ARCH_ALT="$ARCH"
        ;;
esac
info "Architecture: ${ARCH} (${ARCH_ALT})"

# ---------------------------------------------------------------------------
# Initial package cache refresh
# ---------------------------------------------------------------------------
if [[ "$DISTRO_FAMILY" == "debian" ]]; then
    info "Refreshing apt cache …"
    apt-get update -y
    apt-get install -y ca-certificates curl gnupg unzip lsb-release software-properties-common apt-transport-https
elif [[ "$DISTRO_FAMILY" == "rhel" ]]; then
    info "Refreshing ${PKG_MGR} cache …"
    $PKG_MGR makecache -y
    $PKG_MGR install -y ca-certificates curl gnupg2 unzip
fi

###############################################################################
# Group A — Core System Tools
###############################################################################

install_git() {
    already_installed git && return 0
    info "Installing git …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        apt-get install -y git
    else
        $PKG_MGR install -y git
    fi
    true
}

install_python3() {
    already_installed python3 && return 0
    info "Installing Python 3 …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        apt-get install -y python3 python3-pip python3-venv
    else
        $PKG_MGR install -y python3 python3-pip
    fi
    true
}

install_jq() {
    already_installed jq && return 0
    info "Installing jq …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        apt-get install -y jq
    else
        $PKG_MGR install -y jq
    fi
    true
}

install_bubblewrap() {
    already_installed bwrap bubblewrap && return 0
    info "Installing bubblewrap …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        apt-get install -y bubblewrap
    else
        $PKG_MGR install -y bubblewrap
    fi
    true
}

install_socat() {
    already_installed socat && return 0
    info "Installing socat …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        apt-get install -y socat
    else
        $PKG_MGR install -y socat
    fi
    true
}

install_nodejs() {
    already_installed node nodejs && return 0
    info "Installing Node.js LTS via NodeSource …"
    local NODE_MAJOR=22
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        mkdir -p /etc/apt/keyrings
        curl -fsSL "https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key" \
            | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg --yes
        echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main" \
            > /etc/apt/sources.list.d/nodesource.list
        apt-get update -y
        apt-get install -y nodejs
    else
        curl -fsSL "https://rpm.nodesource.com/setup_${NODE_MAJOR}.x" | bash -
        $PKG_MGR install -y nodejs
    fi
    true
}

###############################################################################
# Group B — Cloud CLIs
###############################################################################

install_awscli() {
    already_installed aws awscli && return 0
    info "Installing AWS CLI v2 …"
    local tmpdir
    tmpdir="$(mktemp -d)"
    local aws_arch="$ARCH"
    # AWS uses x86_64 / aarch64 directly
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${aws_arch}.zip" -o "${tmpdir}/awscliv2.zip"
    (cd "$tmpdir" && unzip -qo awscliv2.zip)
    "${tmpdir}/aws/install" --update || "${tmpdir}/aws/install"
    rm -rf "$tmpdir"
    true
}

install_azcli() {
    already_installed az azcli && return 0
    info "Installing Azure CLI …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        mkdir -p /etc/apt/keyrings
        curl -fsSL https://packages.microsoft.com/keys/microsoft.asc \
            | gpg --dearmor -o /etc/apt/keyrings/microsoft.gpg --yes
        chmod 644 /etc/apt/keyrings/microsoft.gpg
        echo "deb [arch=${ARCH_ALT} signed-by=/etc/apt/keyrings/microsoft.gpg] https://packages.microsoft.com/repos/azure-cli/ $(lsb_release -cs) main" \
            > /etc/apt/sources.list.d/azure-cli.list
        apt-get update -y
        apt-get install -y azure-cli
    else
        rpm --import https://packages.microsoft.com/keys/microsoft.asc
        cat > /etc/yum.repos.d/azure-cli.repo <<'REPO'
[azure-cli]
name=Azure CLI
baseurl=https://packages.microsoft.com/yumrepos/azure-cli
enabled=1
gpgcheck=1
gpgkey=https://packages.microsoft.com/keys/microsoft.asc
REPO
        $PKG_MGR install -y azure-cli
    fi
    true
}

install_gcloud() {
    already_installed gcloud && return 0
    info "Installing Google Cloud CLI …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg \
            | gpg --dearmor -o /usr/share/keyrings/cloud.google.gpg --yes
        echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" \
            > /etc/apt/sources.list.d/google-cloud-sdk.list
        apt-get update -y
        apt-get install -y google-cloud-cli
    else
        cat > /etc/yum.repos.d/google-cloud-sdk.repo <<'REPO'
[google-cloud-cli]
name=Google Cloud CLI
baseurl=https://packages.cloud.google.com/yum/repos/cloud-sdk-el9-x86_64
enabled=1
gpgcheck=1
repo_gpgcheck=0
gpgkey=https://packages.cloud.google.com/yum/doc/rpm-package-key.gpg
REPO
        $PKG_MGR install -y google-cloud-cli
    fi
    true
}

install_eksctl() {
    already_installed eksctl && return 0
    info "Installing eksctl …"
    local tmpdir
    tmpdir="$(mktemp -d)"
    local eksctl_arch="$ARCH_ALT"
    curl -fsSL "https://github.com/eksctl-io/eksctl/releases/latest/download/eksctl_Linux_${eksctl_arch}.tar.gz" \
        -o "${tmpdir}/eksctl.tar.gz"
    tar -xzf "${tmpdir}/eksctl.tar.gz" -C "${tmpdir}"
    install -m 0755 "${tmpdir}/eksctl" /usr/local/bin/eksctl
    rm -rf "$tmpdir"
    true
}

###############################################################################
# Group C — Infrastructure as Code & Config Management
###############################################################################

setup_hashicorp_repo() {
    # Shared repo setup for Terraform, Packer, and Vault.
    # Guard uses file existence check so it works across subshells.
    if [[ "$DISTRO_FAMILY" == "debian" && -f /etc/apt/sources.list.d/hashicorp.list ]]; then
        return 0
    fi
    if [[ "$DISTRO_FAMILY" == "rhel" && -f /etc/yum.repos.d/hashicorp.repo ]]; then
        return 0
    fi
    info "Setting up HashiCorp repository …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        curl -fsSL https://apt.releases.hashicorp.com/gpg \
            | gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg --yes
        echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" \
            > /etc/apt/sources.list.d/hashicorp.list
        apt-get update -y
    else
        $PKG_MGR install -y yum-utils || true
        $PKG_MGR config-manager --add-repo https://rpm.releases.hashicorp.com/RHEL/hashicorp.repo 2>/dev/null \
            || $PKG_MGR config-manager addrepo --from-repofile=https://rpm.releases.hashicorp.com/RHEL/hashicorp.repo 2>/dev/null \
            || true
    fi
}

install_terraform() {
    already_installed terraform && return 0
    info "Installing Terraform …"
    setup_hashicorp_repo
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        apt-get install -y terraform
    else
        $PKG_MGR install -y terraform
    fi
    true
}

install_packer() {
    already_installed packer && return 0
    info "Installing Packer …"
    setup_hashicorp_repo
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        apt-get install -y packer
    else
        $PKG_MGR install -y packer
    fi
    true
}

install_vault() {
    already_installed vault && return 0
    info "Installing Vault …"
    setup_hashicorp_repo
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        apt-get install -y vault
    else
        $PKG_MGR install -y vault
    fi
    true
}

install_ansible() {
    already_installed ansible && return 0
    info "Installing Ansible via pip …"
    pip3 install --break-system-packages --upgrade ansible
    true
}

###############################################################################
# Group D — Container & Kubernetes Tools
###############################################################################

install_docker() {
    already_installed docker && return 0
    info "Installing Docker …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        # Remove old/conflicting packages
        for pkg in docker.io docker-doc docker-compose podman-docker containerd runc; do
            apt-get remove -y "$pkg" 2>/dev/null || true
        done
        mkdir -p /etc/apt/keyrings
        curl -fsSL "https://download.docker.com/linux/${ID}/gpg" \
            | gpg --dearmor -o /etc/apt/keyrings/docker.gpg --yes
        chmod 644 /etc/apt/keyrings/docker.gpg
        echo \
            "deb [arch=${ARCH_ALT} signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/${ID} $(lsb_release -cs) stable" \
            > /etc/apt/sources.list.d/docker.list
        apt-get update -y
        apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    else
        $PKG_MGR remove -y docker docker-client docker-client-latest docker-common \
            docker-latest docker-latest-logrotate docker-logrotate docker-engine 2>/dev/null || true
        $PKG_MGR install -y yum-utils || true
        $PKG_MGR config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo 2>/dev/null \
            || $PKG_MGR config-manager addrepo --from-repofile=https://download.docker.com/linux/centos/docker-ce.repo 2>/dev/null \
            || true
        $PKG_MGR install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    fi
    systemctl enable --now docker || true
    true
}

install_kubectl() {
    already_installed kubectl && return 0
    info "Installing kubectl …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        mkdir -p /etc/apt/keyrings
        curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.32/deb/Release.key \
            | gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg --yes
        echo "deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.32/deb/ /" \
            > /etc/apt/sources.list.d/kubernetes.list
        apt-get update -y
        apt-get install -y kubectl
    else
        cat > /etc/yum.repos.d/kubernetes.repo <<'REPO'
[kubernetes]
name=Kubernetes
baseurl=https://pkgs.k8s.io/core:/stable:/v1.32/rpm/
enabled=1
gpgcheck=1
gpgkey=https://pkgs.k8s.io/core:/stable:/v1.32/rpm/repodata/repomd.xml.key
REPO
        $PKG_MGR install -y kubectl
    fi
    true
}

install_helm() {
    already_installed helm && return 0
    info "Installing Helm …"
    curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
    true
}

install_trivy() {
    already_installed trivy && return 0
    info "Installing Trivy …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        mkdir -p /etc/apt/keyrings
        curl -fsSL https://aquasecurity.github.io/trivy-repo/deb/public.key \
            | gpg --dearmor -o /usr/share/keyrings/trivy.gpg --yes
        echo "deb [signed-by=/usr/share/keyrings/trivy.gpg] https://aquasecurity.github.io/trivy-repo/deb generic main" \
            > /etc/apt/sources.list.d/trivy.list
        apt-get update -y
        apt-get install -y trivy
    else
        cat > /etc/yum.repos.d/trivy.repo <<'REPO'
[trivy]
name=Trivy repository
baseurl=https://aquasecurity.github.io/trivy-repo/rpm/releases/$basearch/
gpgcheck=0
enabled=1
REPO
        $PKG_MGR install -y trivy
    fi
    true
}

###############################################################################
# Group E — Developer CLIs & AI Tools
###############################################################################

install_gh() {
    already_installed gh && return 0
    info "Installing GitHub CLI (gh) …"
    if [[ "$DISTRO_FAMILY" == "debian" ]]; then
        mkdir -p /etc/apt/keyrings
        curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
            -o /etc/apt/keyrings/githubcli-archive-keyring.gpg
        chmod 644 /etc/apt/keyrings/githubcli-archive-keyring.gpg
        echo "deb [arch=${ARCH_ALT} signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
            > /etc/apt/sources.list.d/github-cli.list
        apt-get update -y
        apt-get install -y gh
    else
        $PKG_MGR install -y 'dnf-command(config-manager)' 2>/dev/null || true
        $PKG_MGR config-manager --add-repo https://cli.github.com/packages/rpm/gh-cli.repo 2>/dev/null \
            || $PKG_MGR config-manager addrepo --from-repofile=https://cli.github.com/packages/rpm/gh-cli.repo 2>/dev/null \
            || true
        $PKG_MGR install -y gh
    fi
    true
}

install_yq() {
    already_installed yq && return 0
    info "Installing yq …"
    local yq_arch="$ARCH_ALT"
    curl -fsSL "https://github.com/mikefarah/yq/releases/latest/download/yq_linux_${yq_arch}" \
        -o /usr/local/bin/yq
    chmod +x /usr/local/bin/yq
    true
}

install_gh_copilot() {
    if ! command_exists npm; then
        warn "npm not found — skipping GitHub Copilot CLI."
        return 2
    fi
    npm_pkg_installed @github/copilot "GitHub Copilot CLI" && return 0
    info "Installing GitHub Copilot CLI …"
    npm install -g @github/copilot
    true
}

install_claude_code() {
    if ! command_exists npm; then
        warn "npm not found — skipping Claude Code."
        return 2
    fi
    already_installed claude "Claude Code" && return 0
    info "Installing Claude Code …"
    npm install -g @anthropic-ai/claude-code
    true
}

install_sandbox_runtime() {
    if ! command_exists npm; then
        warn "npm not found — skipping Sandbox Runtime."
        return 2
    fi
    npm_pkg_installed @anthropic-ai/sandbox-runtime "Sandbox Runtime" && return 0
    info "Installing Anthropic Sandbox Runtime …"
    npm install -g @anthropic-ai/sandbox-runtime
    true
}

install_codex_cli() {
    if ! command_exists npm; then
        warn "npm not found — skipping Codex CLI."
        return 2
    fi
    already_installed codex "Codex CLI" && return 0
    info "Installing Codex CLI …"
    npm install -g @openai/codex
    true
}

###############################################################################
# Main — run all installs
###############################################################################

info "===== Group A: Core System Tools ====="
run_install install_git          "git"
run_install install_python3      "python3"
run_install install_jq           "jq"
run_install install_bubblewrap   "bubblewrap"
run_install install_socat        "socat"
run_install install_nodejs       "nodejs"

info "===== Group B: Cloud CLIs ====="
run_install install_awscli       "awscli"
run_install install_azcli        "azcli"
run_install install_gcloud       "gcloud"
run_install install_eksctl       "eksctl"

info "===== Group C: Infrastructure as Code & Config Management ====="
run_install install_terraform    "terraform"
run_install install_packer       "packer"
run_install install_vault        "vault"
run_install install_ansible      "ansible"

info "===== Group D: Container & Kubernetes Tools ====="
run_install install_docker       "docker"
run_install install_kubectl      "kubectl"
run_install install_helm         "helm"
run_install install_trivy        "trivy"

info "===== Group E: Developer CLIs & AI Tools ====="
run_install install_gh           "gh"
run_install install_yq           "yq"
run_install install_gh_copilot   "gh-copilot"
run_install install_claude_code      "claude-code"
run_install install_sandbox_runtime  "sandbox-runtime"
run_install install_codex_cli        "codex-cli"

###############################################################################
# Post-install — Docker group
###############################################################################

if getent group docker &>/dev/null; then
    if ! id -nG "$REAL_USER" 2>/dev/null | grep -qw docker; then
        info "Adding ${REAL_USER} to the docker group …"
        usermod -aG docker "$REAL_USER"
        warn "You must log out and back in (or run 'newgrp docker') for docker group membership to take effect."
    fi
fi

###############################################################################
# Summary
###############################################################################

get_version() {
    case "$1" in
        git)         git --version 2>/dev/null | awk '{print $3}' ;;
        python3)     python3 --version 2>/dev/null | awk '{print $2}' ;;
        nodejs)      node --version 2>/dev/null ;;
        jq)          jq --version 2>/dev/null ;;
        bubblewrap)  bwrap --version 2>/dev/null | awk '{print $2}' ;;
        socat)       socat -V 2>/dev/null | awk '/socat version/{print $3}' ;;
        awscli)      aws --version 2>/dev/null | awk '{print $1}' | cut -d/ -f2 ;;
        azcli)       az version 2>/dev/null | jq -r '.["azure-cli"]' 2>/dev/null ;;
        gcloud)      gcloud version 2>/dev/null | head -1 | awk '{print $NF}' ;;
        eksctl)      eksctl version 2>/dev/null ;;
        terraform)   terraform version 2>/dev/null | head -1 | awk '{print $NF}' ;;
        packer)      packer version 2>/dev/null | head -1 | awk '{print $NF}' ;;
        vault)       vault version 2>/dev/null | head -1 | awk '{print $2}' ;;
        ansible)     ansible --version 2>/dev/null | head -1 | awk '{print $NF}' | tr -d ']' ;;
        docker)      docker --version 2>/dev/null | awk '{print $3}' | tr -d ',' ;;
        kubectl)     kubectl version --client=true 2>/dev/null | awk '{print $3}' | head -1 ;;
        helm)        helm version --short 2>/dev/null ;;
        trivy)       trivy --version 2>/dev/null | head -1 | awk '{print $2}' ;;
        gh)          gh --version 2>/dev/null | head -1 | awk '{print $3}' ;;
        yq)          yq --version 2>/dev/null | awk '{print $NF}' ;;
        gh-copilot)  npm list -g @github/copilot 2>/dev/null | awk -F@ '/@github\/copilot/{print $NF}' ;;
        claude-code)      claude --version 2>/dev/null ;;
        sandbox-runtime)  npm list -g @anthropic-ai/sandbox-runtime 2>/dev/null | awk -F@ '/sandbox-runtime/{print $NF}' ;;
        codex-cli)        codex --version 2>/dev/null ;;
        *)           echo "" ;;
    esac
}

TOOLS=(
    git python3 jq bubblewrap socat nodejs
    awscli azcli gcloud eksctl
    terraform packer vault ansible
    docker kubectl helm trivy
    gh yq gh-copilot claude-code sandbox-runtime codex-cli
)

printf "\n${CYAN}%-15s %-12s %s${NC}\n" "TOOL" "STATUS" "VERSION"
printf "${CYAN}%-15s %-12s %s${NC}\n"   "----" "------" "-------"

for tool in "${TOOLS[@]}"; do
    status="${TOOL_STATUS[$tool]:-UNKNOWN}"
    if [[ "$status" == "OK" ]]; then
        ver="$(get_version "$tool" 2>/dev/null || echo "n/a")"
        printf "${GREEN}%-15s${NC} %-12s %s\n" "$tool" "$status" "$ver"
    elif [[ "$status" == "SKIPPED" ]]; then
        printf "${YELLOW}%-15s${NC} %-12s %s\n" "$tool" "$status" "-"
    else
        printf "${RED}%-15s${NC} %-12s %s\n" "$tool" "$status" "-"
    fi
done

printf "\n"
info "Installation complete."
