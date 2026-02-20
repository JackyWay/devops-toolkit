# DevOps Toolkit Installer

A single bash script that installs 24 DevOps, cloud, and AI CLI tools in unattended mode. Detects whether the host is **Debian/Ubuntu** or **RHEL/CentOS/Fedora** and uses the correct package manager and vendor-official installation method for each tool.

## Quick Start

```bash
git clone <repo-url> devops-toolkit
cd devops-toolkit
sudo ./install-tools.sh
```

## Usage

```bash
# Install missing tools only (skips already-installed tools)
sudo ./install-tools.sh

# Force reinstall/upgrade all tools
sudo ./install-tools.sh --upgrade

# Show help
./install-tools.sh --help
```

## Tools Installed

### Group A — Core System Tools

| Tool | Binary | Debian/Ubuntu | RHEL/CentOS/Fedora |
|------|--------|---------------|---------------------|
| Git | `git` | apt | dnf/yum |
| Python 3 | `python3` | apt (+ pip, venv) | dnf/yum (+ pip) |
| jq | `jq` | apt | dnf/yum |
| bubblewrap | `bwrap` | apt | dnf/yum |
| socat | `socat` | apt | dnf/yum |
| Node.js 22 LTS | `node`, `npm` | NodeSource apt repo | NodeSource yum repo |

### Group B — Cloud CLIs

| Tool | Binary | Method |
|------|--------|--------|
| AWS CLI v2 | `aws` | Official binary installer (arch-aware) |
| Azure CLI | `az` | Microsoft apt/yum repo |
| Google Cloud CLI | `gcloud` | Google apt/yum repo |
| eksctl | `eksctl` | Binary download from GitHub releases |

### Group C — Infrastructure as Code & Config Management

| Tool | Binary | Method |
|------|--------|--------|
| Terraform | `terraform` | HashiCorp apt/yum repo |
| Packer | `packer` | HashiCorp apt/yum repo (shared) |
| Vault | `vault` | HashiCorp apt/yum repo (shared) |
| Ansible | `ansible` | `pip3 install ansible` |

### Group D — Container & Kubernetes Tools

| Tool | Binary | Method |
|------|--------|--------|
| Docker CE | `docker` | Docker official apt/yum repo (includes buildx + compose plugins) |
| kubectl | `kubectl` | Kubernetes apt/yum repo |
| Helm | `helm` | Official install script |
| Trivy | `trivy` | Aqua Security apt/yum repo |

### Group E — Developer CLIs & AI Tools

| Tool | Binary | Method |
|------|--------|--------|
| GitHub CLI | `gh` | GitHub apt/yum repo |
| yq | `yq` | Binary download from GitHub releases |
| GitHub Copilot CLI | — | `npm install -g @github/copilot` |
| Claude Code | `claude` | `npm install -g @anthropic-ai/claude-code` |
| Sandbox Runtime | — | `npm install -g @anthropic-ai/sandbox-runtime` |
| Codex CLI | `codex` | `npm install -g @openai/codex` |

## Requirements

- **OS**: Debian/Ubuntu or RHEL/CentOS/Fedora
- **Arch**: x86_64 or aarch64
- **Privileges**: Must be run as root or via `sudo`

## How It Works

1. **OS detection** — reads `/etc/os-release` to determine distro family and selects `apt-get`, `dnf`, or `yum`
2. **Architecture detection** — uses `uname -m` for arch-aware binary downloads
3. **Skip checks** — each tool checks if its binary is already on `$PATH`; if so, it skips installation (use `--upgrade` to override)
4. **Isolated failures** — each install runs in a subshell so one tool failure does not abort the rest
5. **Summary table** — prints status (OK / SKIPPED / FAILED) and version for every tool at the end

## Verification

After a successful run, verify all tools:

```bash
git --version && python3 --version && node --version && npm --version
jq --version && bwrap --version && socat -V | grep "socat version"
aws --version && az version && gcloud version && eksctl version
terraform version && packer version && vault version && ansible --version
docker --version && kubectl version --client && helm version && trivy --version
gh --version && yq --version
claude --version && codex --version
```

## License

MIT
