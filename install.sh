#!/bin/bash
# ═══════════════════════════════════════════════════════════════════════════════
# NemoClaw Installer v1.0.0
# ═══════════════════════════════════════════════════════════════════════════════
# One-click installation script for NemoClaw Installer
# 
# Usage:
#   bash install.sh --key NMCL-XXXX-XXXX-XXXX [options]
#   curl -LsSf https://nemoclaw-installer.vercel.app/install.sh | sh -s -- --key NMCL-XXXX-XXXX-XXXX
#
# Options:
#   --key XXXX              (required) License key from customer email
#   --sandbox NAME          (optional) Sandbox name, default: "my-assistant"
#   --model MODEL_ID        (optional) Model for vLLM, default: "Qwen/Qwen3-9B"
#   --host user@server      (optional) Remote SSH host for VPS installation
#   --target TYPE           (optional) Target: laptop|vps|docker, auto-detect if omitted
#   --dry-run               (optional) Show what would run without executing
#   --help                  (optional) Show this help message
#
# Examples:
#   bash install.sh --key NMCL-1234-5678-ABCD
#   bash install.sh --key NMCL-1234-5678-ABCD --sandbox my-agent --dry-run
#   curl -LsSf https://nemoclaw-installer.vercel.app/install.sh | sh -s -- --key NMCL-1234-5678-ABCD --sandbox my-agent
#
# ═══════════════════════════════════════════════════════════════════════════════

set -u  # Exit on undefined variable
trap 'handle_error $? $LINENO' ERR  # Trap errors

# ═══════════════════════════════════════════════════════════════════════════════
# CONFIGURATION & DEFAULTS
# ═══════════════════════════════════════════════════════════════════════════════

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${SCRIPT_DIR}/nemoclaw-install-$(date +%s).log"
API_ENDPOINT="https://nemoclaw-installer.vercel.app"

# Default values
KEY=""
SANDBOX="my-assistant"
MODEL="Qwen/Qwen3-9B"
HOST=""
TARGET=""
DRY_RUN=false

# Detect platform
OS=""
OS_VERSION=""
PYTHON_CMD=""
PIP_CMD=""

# Install state tracking for idempotency
INSTALL_STATE_FILE="${SCRIPT_DIR}/.nemoclaw-install-state"

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'  # No Color

# ═══════════════════════════════════════════════════════════════════════════════
# HELPER FUNCTIONS
# ═══════════════════════════════════════════════════════════════════════════════

log() {
  local level="$1"
  shift
  local message="$@"
  local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
  echo "[${timestamp}] [${level}] ${message}" | tee -a "$LOG_FILE"
}

log_info() { log "INFO" "$@"; }
log_error() { log "ERROR" "$@"; }
log_success() { echo -e "${GREEN}✓${NC} $@" | tee -a "$LOG_FILE"; }
log_warning() { echo -e "${YELLOW}⚠ $@${NC}" | tee -a "$LOG_FILE"; }
log_step() { echo -e "${BLUE}→${NC} $@" | tee -a "$LOG_FILE"; }

print_header() {
  echo "" | tee -a "$LOG_FILE"
  echo "═════════════════════════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"
  echo "$1" | tee -a "$LOG_FILE"
  echo "═════════════════════════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"
  echo "" | tee -a "$LOG_FILE"
}

print_footer() {
  echo "" | tee -a "$LOG_FILE"
  echo "═════════════════════════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"
  echo "$1" | tee -a "$LOG_FILE"
  echo "═════════════════════════════════════════════════════════════════════════════════" | tee -a "$LOG_FILE"
  echo "" | tee -a "$LOG_FILE"
}

handle_error() {
  local exit_code=$1
  local line_no=$2
  log_error "Script failed at line $line_no with exit code $exit_code"
  log_error "Last 20 lines of log:"
  tail -20 "$LOG_FILE" | tee -a "$LOG_FILE"
  echo "" | tee -a "$LOG_FILE"
  echo -e "${RED}❌ Installation failed${NC}" | tee -a "$LOG_FILE"
  echo "Review the log: $LOG_FILE" | tee -a "$LOG_FILE"
  echo "Support: support@nemoclaw.sh" | tee -a "$LOG_FILE"
  exit $exit_code
}

show_help() {
  cat << EOF
NemoClaw Installer v1.0.0 - One-click NVIDIA NemoClaw Setup

USAGE:
  bash install.sh --key NMCL-XXXX-XXXX-XXXX [options]
  curl -LsSf https://nemoclaw-installer.vercel.app/install.sh | sh -s -- --key NMCL-XXXX-XXXX-XXXX --sandbox my-agent

REQUIRED:
  --key KEY               License key (format: NMCL-XXXX-XXXX-XXXX)

OPTIONS:
  --sandbox NAME          Sandbox/agent name (default: my-assistant)
  --model MODEL_ID        vLLM model ID (default: Qwen/Qwen3-9B)
  --host user@server      Remote SSH host for VPS installation
  --target TYPE           Installation target: laptop|vps|docker (auto-detect if omitted)
  --dry-run               Show commands without executing
  --help                  Show this help message

EXAMPLES:
  bash install.sh --key NMCL-1234-5678-ABCD
  bash install.sh --key NMCL-1234-5678-ABCD --sandbox my-agent --model Meta-Llama-3.1-8B
  bash install.sh --key NMCL-1234-5678-ABCD --dry-run
  curl -s https://nemoclaw-installer.vercel.app/install.sh | bash -s -- --key NMCL-1234-5678-ABCD

TROUBLESHOOTING:
  - Check log file: cat nemoclaw-install-*.log
  - Verify dependencies: python3 --version, git --version, which curl
  - Check internet: curl -I https://nemoclaw-installer.vercel.app
  - On macOS: may need Xcode Command Line Tools: xcode-select --install
  - On Linux: may need sudo for firewall rules

SUPPORT:
  Email: support@nemoclaw.sh
  Docs:  https://nemoclaw.sh/docs
  Issues: https://github.com/aporeddi1416/nemoclaw-installer-/issues

EOF
}

# ═══════════════════════════════════════════════════════════════════════════════
# ARGUMENT PARSING
# ═══════════════════════════════════════════════════════════════════════════════

parse_arguments() {
  while [[ $# -gt 0 ]]; do
    case $1 in
      --key)
        KEY="$2"
        shift 2
        ;;
      --sandbox)
        SANDBOX="$2"
        shift 2
        ;;
      --model)
        MODEL="$2"
        shift 2
        ;;
      --host)
        HOST="$2"
        shift 2
        ;;
      --target)
        TARGET="$2"
        shift 2
        ;;
      --dry-run)
        DRY_RUN=true
        shift
        ;;
      --help)
        show_help
        exit 0
        ;;
      *)
        log_error "Unknown option: $1"
        show_help
        exit 1
        ;;
    esac
  done
}

# ═══════════════════════════════════════════════════════════════════════════════
# PREFLIGHT CHECKS
# ═══════════════════════════════════════════════════════════════════════════════

detect_os() {
  case "$(uname -s)" in
    Darwin*)
      OS="macOS"
      OS_VERSION=$(sw_vers -productVersion)
      log_success "Detected macOS $OS_VERSION"
      ;;
    Linux*)
      OS="Linux"
      if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS_VERSION="${VERSION_ID:-unknown}"
        if [ -n "${PRETTY_NAME:-}" ]; then
          log_success "Detected $PRETTY_NAME"
        fi
      else
        log_warning "Could not detect Linux distribution version"
      fi
      ;;
    MINGW*|MSYS*|CYGWIN*)
      log_error "Windows detected. Please use PowerShell installer instead:"
      log_error "  See: https://nemoclaw.sh/install-windows"
      exit 1
      ;;
    *)
      log_error "Unsupported OS: $(uname -s)"
      exit 1
      ;;
  esac
}

check_python() {
  log_step "Checking Python 3.10+..."
  
  for cmd in python3 python; do
    if command -v "$cmd" &> /dev/null; then
      local version=$($cmd --version 2>&1 | awk '{print $2}')
      local major=$(echo $version | cut -d. -f1)
      local minor=$(echo $version | cut -d. -f2)
      
      if [ "$major" -eq 3 ] && [ "$minor" -ge 10 ]; then
        PYTHON_CMD="$cmd"
        PIP_CMD="${cmd%3}/pip3"
        [ ! -x "$PIP_CMD" ] && PIP_CMD="${cmd%3}/pip"
        log_success "Found $cmd v$version"
        return 0
      fi
    fi
  done
  
  log_error "Python 3.10+ not found. Install it:"
  if [ "$OS" = "macOS" ]; then
    log_error "  brew install python@3.11"
  elif [ "$OS" = "Linux" ]; then
    log_error "  sudo apt-get update && sudo apt-get install python3.11 python3.11-pip python3.11-venv"
  fi
  exit 1
}

check_git() {
  log_step "Checking git..."
  if ! command -v git &> /dev/null; then
    log_error "git not found. Install it:"
    if [ "$OS" = "macOS" ]; then
      log_error "  brew install git"
    elif [ "$OS" = "Linux" ]; then
      log_error "  sudo apt-get install git"
    fi
    exit 1
  fi
  local version=$(git --version | awk '{print $3}')
  log_success "Found git v$version"
}

check_curl() {
  log_step "Checking curl/wget..."
  if ! command -v curl &> /dev/null && ! command -v wget &> /dev/null; then
    log_error "Neither curl nor wget found. Install one:"
    if [ "$OS" = "macOS" ]; then
      log_error "  brew install curl"
    elif [ "$OS" = "Linux" ]; then
      log_error "  sudo apt-get install curl"
    fi
    exit 1
  fi
  
  if command -v curl &> /dev/null; then
    log_success "Found curl"
  else
    log_success "Found wget"
  fi
}

check_sudo() {
  log_step "Checking sudo access..."
  if ! sudo -n true 2>/dev/null; then
    log_warning "You may be prompted for sudo password during installation"
  else
    log_success "sudo access available"
  fi
}

check_internet() {
  log_step "Checking internet connectivity..."
  if ! curl -s --max-time 5 -o /dev/null "https://nemoclaw-installer.vercel.app"; then
    log_error "Cannot reach nemoclaw-installer.vercel.app"
    log_error "Check your internet connection and firewall"
    exit 1
  fi
  log_success "Internet connectivity OK"
}

run_preflight_checks() {
  print_header "PRE-FLIGHT CHECKS"
  
  detect_os
  check_python
  check_git
  check_curl
  check_sudo
  check_internet
  
  if [ -z "$KEY" ]; then
    log_error "Required: --key argument is missing"
    show_help
    exit 1
  fi
  
  log_success "All pre-flight checks passed"
}

# ═══════════════════════════════════════════════════════════════════════════════
# LICENSE VALIDATION
# ═══════════════════════════════════════════════════════════════════════════════

validate_license() {
  print_header "LICENSE VALIDATION"
  
  log_step "Validating license key with API..."
  
  local response=$(curl -s -X POST \
    -H "Content-Type: application/json" \
    -d "{\"key\":\"$KEY\"}" \
    "$API_ENDPOINT/api/validate-key")
  
  if [ $? -ne 0 ]; then
    log_error "Failed to reach API endpoint: $API_ENDPOINT/api/validate-key"
    exit 1
  fi
  
  local valid=$(echo "$response" | grep -o '"valid":[^,}]*' | cut -d: -f2 | tr -d ' ')
  
  if [ "$valid" != "true" ]; then
    local error=$(echo "$response" | grep -o '"error":"[^"]*' | cut -d'"' -f4)
    log_error "License validation failed: $error"
    log_error "Purchase a license: https://nemoclaw.sh"
    exit 1
  fi
  
  # Extract session token and metadata
  SESSION_TOKEN=$(echo "$response" | grep -o '"sessionToken":"[^"]*' | cut -d'"' -f4)
  EMAIL=$(echo "$response" | grep -o '"email":"[^"]*' | cut -d'"' -f4)
  API_TARGET=$(echo "$response" | grep -o '"target":"[^"]*' | cut -d'"' -f4)
  
  # Auto-detect target if not provided
  if [ -z "$TARGET" ]; then
    TARGET="${API_TARGET:-laptop}"
  fi
  
  log_success "License valid for $EMAIL"
  log_success "Installation target: $TARGET"
  log_success "Session token: ${SESSION_TOKEN:0:8}..."
}

# ═══════════════════════════════════════════════════════════════════════════════
# IDEMPOTENCY & STATE TRACKING
# ═══════════════════════════════════════════════════════════════════════════════

mark_step_done() {
  local step=$1
  echo "$step" >> "$INSTALL_STATE_FILE"
}

step_already_done() {
  local step=$1
  [ -f "$INSTALL_STATE_FILE" ] && grep -q "^$step$" "$INSTALL_STATE_FILE"
}

# ═══════════════════════════════════════════════════════════════════════════════
# EXECUTION HELPERS
# ═══════════════════════════════════════════════════════════════════════════════

execute_command() {
  local step_name="$1"
  local command="$2"
  
  log_info ">> $command"
  
  if [ "$DRY_RUN" = true ]; then
    log_warning "[DRY-RUN] Would execute: $command"
    return 0
  fi
  
  if eval "$command" >> "$LOG_FILE" 2>&1; then
    return 0
  else
    log_error "Failed: $command"
    return 1
  fi
}

# ═══════════════════════════════════════════════════════════════════════════════
# INSTALLATION STEPS (9 TOTAL)
# ═══════════════════════════════════════════════════════════════════════════════

step_1_openshell_runtime() {
  local step_id="step_1_openshell"
  
  if step_already_done "$step_id"; then
    log_warning "Step 1 already completed, skipping..."
    return 0
  fi
  
  log_step "Step 1/9: Installing OpenShell runtime..."
  
  if [ "$DRY_RUN" = false ] && command -v openShell &> /dev/null; then
    log_success "OpenShell already installed, skipping download..."
  else
    execute_command "openshell-install" \
      "curl -LsSf https://raw.githubusercontent.com/NVIDIA/OpenShell/main/install.sh | sh" \
      || return 1
  fi
  
  if [ "$DRY_RUN" = false ]; then
    if ! command -v openShell &> /dev/null; then
      log_error "OpenShell installation failed"
      return 1
    fi
    local version=$(openShell --version 2>/dev/null || echo "unknown")
    log_success "OpenShell v$version installed"
  else
    log_success "OpenShell installation command ready"
  fi
  
  mark_step_done "$step_id"
}

step_2_clone_repo() {
  local step_id="step_2_clone_repo"
  
  if step_already_done "$step_id"; then
    log_warning "Step 2 already completed, skipping..."
    return 0
  fi
  
  log_step "Step 2/9: Cloning NemoClaw repository..."
  
  if [ "$DRY_RUN" = false ]; then
    if [ -d "NemoClaw" ]; then
      log_warning "NemoClaw directory exists, removing..."
      rm -rf NemoClaw
    fi
  fi
  
  execute_command "clone-nemoclaw" \
    "git clone https://github.com/NVIDIA/NemoClaw.git" \
    || return 1
  
  log_success "Repository cloned to $(pwd)/NemoClaw"
  mark_step_done "$step_id"
}

step_3_run_installer() {
  local step_id="step_3_run_installer"
  
  if step_already_done "$step_id"; then
    log_warning "Step 3 already completed, skipping..."
    return 0
  fi
  
  log_step "Step 3/9: Running NemoClaw setup..."
  
  if [ ! -d "NemoClaw" ]; then
    log_error "NemoClaw directory not found. Run step 2 first."
    return 1
  fi
  
  execute_command "nemoclaw-setup" \
    "cd NemoClaw && chmod +x install.sh && ./install.sh" \
    || return 1
  
  log_success "NemoClaw setup completed"
  mark_step_done "$step_id"
}

step_4_firewall_openshell() {
  local step_id="step_4_firewall_openshell"
  
  if step_already_done "$step_id"; then
    log_warning "Step 4 already completed, skipping..."
    return 0
  fi
  
  log_step "Step 4/9: Configuring firewall for OpenShell cluster..."
  
  if [ "$OS" = "macOS" ]; then
    log_warning "macOS: Hardware firewall typically open between containers. Skipping software rules."
  else
    execute_command "firewall-openshell" \
      "sudo ufw allow proto tcp from 172.18.0.0/16 to any port 8000 comment 'Allow OpenShell cluster to vLLM'" \
      || return 1
  fi
  
  log_success "OpenShell cluster firewall rule configured"
  mark_step_done "$step_id"
}

step_5_firewall_docker() {
  local step_id="step_5_firewall_docker"
  
  if step_already_done "$step_id"; then
    log_warning "Step 5 already completed, skipping..."
    return 0
  fi
  
  log_step "Step 5/9: Configuring firewall for Docker bridge..."
  
  if [ "$OS" = "macOS" ]; then
    log_warning "macOS: Hardware firewall typically open between containers. Skipping software rules."
  else
    execute_command "firewall-docker" \
      "sudo ufw allow proto tcp from 172.17.0.0/16 to any port 8000 comment 'Allow Docker bridge to vLLM'" \
      || return 1
  fi
  
  log_success "Docker bridge firewall rule configured"
  mark_step_done "$step_id"
}

step_6_configure_vllm() {
  local step_id="step_6_configure_vllm"
  
  if step_already_done "$step_id"; then
    log_warning "Step 6 already completed, skipping..."
    return 0
  fi
  
  log_step "Step 6/9: Configuring vLLM with model: $MODEL..."
  
  execute_command "vllm-config" \
    "openShell inference set --provider vllm-local --model \"$MODEL\" --no-verify" \
    || return 1
  
  log_success "vLLM configured with model: $MODEL"
  mark_step_done "$step_id"
}

step_7_connect_sandbox() {
  local step_id="step_7_connect_sandbox"
  
  if step_already_done "$step_id"; then
    log_warning "Step 7 already completed, skipping..."
    return 0
  fi
  
  log_step "Step 7/9: Registering sandbox: $SANDBOX..."
  
  execute_command "sandbox-connect" \
    "nemoclaw \"$SANDBOX\" connect" \
    || return 1
  
  log_success "Sandbox registered: $SANDBOX"
  mark_step_done "$step_id"
}

step_8_test_agent() {
  local step_id="step_8_test_agent"
  
  if step_already_done "$step_id"; then
    log_warning "Step 8 already completed, skipping..."
    return 0
  fi
  
  log_step "Step 8/9: Testing agent connectivity..."
  
  execute_command "agent-test" \
    "openclaw agent --agent main --local -m \"Hello, are you running locally?\" --session-id test" \
    || return 1
  
  log_success "Agent test passed"
  mark_step_done "$step_id"
}

step_9_launch_tui() {
  local step_id="step_9_launch_tui"
  
  if step_already_done "$step_id"; then
    log_warning "Step 9 already completed, skipping..."
    return 0
  fi
  
  log_step "Step 9/9: Launching interactive TUI..."
  
  if [ "$DRY_RUN" = false ]; then
    log_info "Opening NemoClaw terminal user interface..."
    # TUI should run in foreground
    openclaw tui
  else
    log_warning "[DRY-RUN] Would launch: openclaw tui"
  fi
  
  mark_step_done "$step_id"
}

run_installation() {
  print_header "INSTALLATION (9 STEPS)"
  
  step_1_openshell_runtime || return 1
  step_2_clone_repo || return 1
  step_3_run_installer || return 1
  step_4_firewall_openshell || return 1
  step_5_firewall_docker || return 1
  step_6_configure_vllm || return 1
  step_7_connect_sandbox || return 1
  step_8_test_agent || return 1
  step_9_launch_tui || return 1
}

# ═══════════════════════════════════════════════════════════════════════════════
# SUCCESS COMPLETION
# ═══════════════════════════════════════════════════════════════════════════════

print_completion() {
  print_footer "✅ NemoClaw Installation Complete!"
  
  cat << EOF | tee -a "$LOG_FILE"
Your sandbox is ready: ${BLUE}$SANDBOX${NC}
Model: ${BLUE}$MODEL${NC}
License Key: ${BLUE}${KEY:0:4}...${KEY: -4}${NC}
Installation Log: ${BLUE}$LOG_FILE${NC}

${GREEN}NEXT STEPS:${NC}
  1. The TUI is now open—start chatting with your AI assistant!
  2. To restart later: ${BLUE}openclaw tui${NC}
  3. To stop: close the terminal window or press Ctrl+C

${GREEN}DOCUMENTATION:${NC}
  Website: https://nemoclaw.sh
  Docs:    https://nemoclaw.sh/docs
  Support: support@nemoclaw.sh
  Issues:  https://github.com/aporeddi1416/nemoclaw-installer-/issues

${GREEN}SYSTEM INFORMATION:${NC}
  OS: $OS $OS_VERSION
  Python: $($PYTHON_CMD --version 2>&1)
  NemoClaw: $(nemoclaw --version 2>/dev/null || echo "installed")

EOF
}

# ═══════════════════════════════════════════════════════════════════════════════
# MAIN EXECUTION
# ═══════════════════════════════════════════════════════════════════════════════

main() {
  print_header "NemoClaw Installer v1.0.0"
  
  log_info "Installation log: $LOG_FILE"
  log_info "Start time: $(date)"
  
  # Parse arguments
  parse_arguments "$@"
  
  # Preflight checks
  run_preflight_checks
  
  # License validation
  validate_license
  
  # Installation
  if [ "$DRY_RUN" = true ]; then
    log_warning "DRY-RUN MODE: Commands will be displayed but not executed"
  fi
  
  if run_installation; then
    print_completion
    exit 0
  else
    handle_error 1 $LINENO
  fi
}

# Execute main function with all arguments
main "$@"
