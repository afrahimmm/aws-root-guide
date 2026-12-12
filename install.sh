#!/bin/bash

# ============================================================
# AWS VPS SETUP PANEL v2
# roote.sh
# ============================================================

set -u

# ---------- COLORS ----------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
WHITE='\033[1;37m'
GRAY='\033[0;90m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

BOLD_RED='\033[1;31m'
BOLD_GREEN='\033[1;32m'
BOLD_YELLOW='\033[1;33m'
BOLD_BLUE='\033[1;34m'
BOLD_CYAN='\033[1;36m'
BOLD_MAGENTA='\033[1;35m'

# ---------- VERSION ----------

APP_VERSION="2.1"
REPO_SLUG="afrahimmm/aws-root-guide"
CREDITS_GITHUB="afrahimmm"
CREDITS_DISCORD="rdxhere.exe"

# Resolve the running commit: use the local checkout if present,
# otherwise ask GitHub what main currently points at. Falls back to
# "unknown" when offline or rate-limited.
resolve_commit() {
    local dir hash

    dir=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)
    if [ -n "$dir" ] && [ -d "$dir/.git" ] && command -v git >/dev/null 2>&1; then
        hash=$(git -C "$dir" rev-parse --short=7 HEAD 2>/dev/null)
    fi

    if [ -z "${hash:-}" ] && command -v curl >/dev/null 2>&1; then
        local -a curl_cmd=(curl)
        command -v timeout >/dev/null 2>&1 && curl_cmd=(timeout 3 curl)
        hash=$("${curl_cmd[@]}" -fsS --connect-timeout 2 --max-time 3 \
            -H 'Accept: application/vnd.github+json' \
            "https://api.github.com/repos/$REPO_SLUG/commits/main" 2>/dev/null \
            | awk -F'"' '/"sha":/ {print substr($4, 1, 7); exit}')
    fi

    printf '%s' "${hash:-unknown}"
}

APP_COMMIT=$(resolve_commit)


# ---------- LOW-LEVEL HELPERS ----------

success() {
    echo -e "  ${BOLD_GREEN}[OK]${NC} $1"
}

error() {
    echo -e "  ${BOLD_RED}[X]${NC} $1"
}

warning() {
    echo -e "  ${BOLD_YELLOW}[!]${NC} $1"
}

info() {
    echo -e "  ${BOLD_CYAN}[i]${NC} $1"
}

step() {
    echo -e "  ${MAGENTA}[>]${NC} $1"
}

separator() {
    printf "${GRAY}%.0s-" {1..44}
    echo -e "${NC}"
}

# Version + credits shown at the top of every screen
ver_line() {
    echo -e "  ${GRAY}v${APP_VERSION}  ${DIM}·${NC} ${GRAY}commit ${APP_COMMIT}${NC}"
    echo -e "  ${DIM}Credits:${NC} ${GRAY}GitHub: ${CREDITS_GITHUB}${NC} ${DIM}·${NC} ${GRAY}Discord: ${CREDITS_DISCORD}${NC}"
}

# ---------- PROMO ----------

PROMO_NAME="Legato Music Bot"
PROMO_URL="https://invite.legatohq.in"

# One-line promo for the menu footer
promo_line() {
    echo -e "  ${MAGENTA}Promo:${NC} ${BOLD}${PROMO_NAME}${NC} ${DIM}·${NC} ${GRAY}${PROMO_URL}${NC}"
}

# Boxed promo banner shown when the panel exits
promo_banner() {
    local width=40
    local text pad

    echo
    echo -e "  ${MAGENTA}+$(printf '%.0s-' {1..42})+${NC}"

    for text in \
        "Promo: ${PROMO_NAME}" \
        "Beautiful music for your server" \
        "${PROMO_URL}"; do

        pad=$(( width - ${#text} ))
        (( pad < 0 )) && pad=0
        printf "  ${MAGENTA}|${NC} ${BOLD_CYAN}%s${NC}%*s ${MAGENTA}|${NC}\n" "$text" "$pad" ""
    done

    echo -e "  ${MAGENTA}+$(printf '%.0s-' {1..42})+${NC}"
}

pause_screen() {
    echo
    safe_read "$(echo -e "  ${DIM}Press ENTER to continue...${NC}")" _UNUSED
}

# Reads from the real controlling terminal, not stdin.
# Fixes the infinite "Invalid option" loop that happens when this
# script's stdin is a pipe (e.g. curl ... | bash) instead of a TTY.
safe_read() {
    local prompt_text="$1"
    local __resultvar="$2"
    local input=""

    if [ ! -e /dev/tty ]; then
        echo
        error "No interactive terminal available for input."
        error "This script needs to be run directly, not piped (e.g. avoid 'curl ... | bash')."
        exit 1
    fi

    if ! read -rp "$prompt_text" input < /dev/tty; then
        echo
        error "Input stream closed unexpectedly (no terminal attached)."
        exit 1
    fi

    printf -v "$__resultvar" '%s' "$input"
}

box_top() {
    echo -e "${CYAN}+==========================================+${NC}"
}

box_bottom() {
    echo -e "${CYAN}+==========================================+${NC}"
}

box_line() {
    local text="$1"
    local pad=$(( 44 - ${#text} ))
    (( pad < 0 )) && pad=0
    printf "${CYAN}|${NC} ${BOLD}%s${NC}%*s${CYAN}|${NC}\n" "$text" "$pad" ""
}

# Typewriter effect for headers, kept fast so it never feels sluggish
typewriter() {
    local text="$1"
    local delay="${2:-0.01}"
    for (( i=0; i<${#text}; i++ )); do
        printf "%s" "${text:$i:1}"
        sleep "$delay"
    done
    echo
}

# Spinner that runs while a background PID is alive
spinner() {
    local pid=$1
    local msg="$2"
    local frames='|/-\'
    local i=0

    tput civis 2>/dev/null

    while kill -0 "$pid" 2>/dev/null; do
        i=$(( (i + 1) % 4 ))
        printf "\r  ${CYAN}[%s]${NC} %s" "${frames:$i:1}" "$msg"
        sleep 0.1
    done

    wait "$pid" 2>/dev/null
    local rc=$?

    printf "\r%*s\r" "$(( ${#msg} + 10 ))" ""
    tput cnorm 2>/dev/null

    return $rc
}

# Runs a command with a spinner + label, returns the command's exit code
run_with_spinner() {
    local msg="$1"
    shift
    ( "$@" ) >/tmp/roote_spinner_out 2>&1 &
    local pid=$!
    spinner "$pid" "$msg"
    local rc=$?
    return $rc
}

# Animated progress bar over N steps, each with its own label
progress_bar() {
    local total=$1
    shift
    local labels=("$@")
    local width=32

    for (( n=1; n<=total; n++ )); do
        local filled=$(( n * width / total ))
        local empty=$(( width - filled ))
        local bar
        bar=$(printf "%${filled}s" "" | tr ' ' '#')
        bar+=$(printf "%${empty}s" "" | tr ' ' '.')
        local label="${labels[$((n-1))]:-Working...}"
        printf "\r  ${CYAN}[%s]${NC} %-28s" "$bar" "$label"
        sleep 0.18
    done
    echo
}

clear_line() {
    printf "\r%*s\r" "80" ""
}

# ---------- SPLASH ----------

splash_screen() {
    clear
    echo
    echo -e "${BOLD_CYAN}"
    cat <<'EOF'
 ____    ____   __  __        _____    ___     ___    _      ____
|  _ \  |  _ \  \ \/ /       |_   _|  / _ \   / _ \  | |    / ___|
| |_) | | | | |  \  /    -     | |   | | | | | | | | | |    \___ \
|  _ <  | |_| |  /  \          | |   | |_| | | |_| | | |___  ___) |
|_| \_\ |____/  /_/\_\         |_|    \___/   \___/  |_____ |____/
EOF
    echo -e "${NC}"
    typewriter "        VPS SETUP PANEL  //  v${APP_VERSION}" 0.008
    ver_line
    echo
    progress_bar 5 \
        "Checking environment" \
        "Loading SSH state" \
        "Reading hostname" \
        "Preparing menu" \
        "Almost there"
    echo
}

# ---------- ROOT CHECK ----------

if [ "$EUID" -ne 0 ]; then
    clear
    echo
    error "This script must be run as root."
    echo
    echo -e "  ${DIM}Run:${NC}"
    echo -e "  ${BOLD_YELLOW}sudo bash roote.sh${NC}"
    echo
    exit 1
fi

# ---------- ROOT LOGIN ----------

enable_root() {

    clear
    box_top
    box_line "ROOT LOGIN CONFIGURATION"
    box_bottom
    ver_line
    echo

    step "Reading current SSH configuration..."
    sleep 0.3

    ROOT_LOGIN=$(sshd -T 2>/dev/null | awk '$1=="permitrootlogin" {print $2}')
    PASSWORD_LOGIN=$(sshd -T 2>/dev/null | awk '$1=="passwordauthentication" {print $2}')

    if [ "$ROOT_LOGIN" = "yes" ] && [ "$PASSWORD_LOGIN" = "yes" ]; then

        success "Root login is already enabled."
        success "Password authentication is already enabled."
        echo

        safe_read "$(echo -e "  ${YELLOW}Do you want to change the root password anyway? [y/N]:${NC} ")" CHANGE_PASS

        if [[ "$CHANGE_PASS" =~ ^[Yy]$ ]]; then
            passwd root
        else
            info "Root password was not changed."
        fi

        return

    fi

    echo
    info "Checking AWS SSH configuration..."
    sleep 0.3
    echo

    SSH_DIR="/etc/ssh/sshd_config.d"
    OVERRIDE="$SSH_DIR/99-root-login.conf"

    mkdir -p "$SSH_DIR"

    # Backup existing override if present
    if [ -f "$OVERRIDE" ]; then
        cp "$OVERRIDE" "$OVERRIDE.backup.$(date +%Y%m%d%H%M%S)"
        info "Existing root SSH configuration backed up."
    fi

    # Create override
    cat > "$OVERRIDE" <<'EOF'
PermitRootLogin yes
PasswordAuthentication yes
EOF

    success "Root SSH configuration created."

    # Fix AWS cloud-init setting
    CLOUD_CONFIG="$SSH_DIR/60-cloudimg-settings.conf"

    if [ -f "$CLOUD_CONFIG" ]; then

        if grep -qE '^PasswordAuthentication[[:space:]]+no' "$CLOUD_CONFIG"; then

            sed -i \
            's/^PasswordAuthentication[[:space:]]\+no/PasswordAuthentication yes/' \
            "$CLOUD_CONFIG"

            success "AWS cloud-init PasswordAuthentication setting fixed."

        else
            info "AWS cloud-init password authentication setting is already OK."
        fi
    fi

    echo
    step "Validating SSH configuration..."

    sleep 0.4

    if sshd -t 2>/tmp/roote_ssh_error; then

        success "SSH configuration is valid."

    else

        error "SSH configuration validation failed."

        echo
        cat /tmp/roote_ssh_error

        echo
        warning "Attempting automatic recovery..."

        rm -f "$OVERRIDE"

        if sshd -t 2>/dev/null; then
            success "Original SSH configuration restored."
        else
            error "SSH configuration is still invalid."
            error "DO NOT close your current SSH session."
            return 1
        fi

        return 1
    fi

    echo
    run_with_spinner "Restarting SSH service..." systemctl restart ssh
    RESTART_RC=$?

    if [ "$RESTART_RC" -eq 0 ]; then
        success "SSH service restarted."
    else
        error "Failed to restart SSH service."
        cat /tmp/roote_spinner_out 2>/dev/null
        return 1
    fi

    echo
    step "Checking final SSH settings..."
    sleep 0.3

    FINAL_ROOT=$(sshd -T 2>/dev/null | awk '$1=="permitrootlogin" {print $2}')
    FINAL_PASSWORD=$(sshd -T 2>/dev/null | awk '$1=="passwordauthentication" {print $2}')

    echo

    if [ "$FINAL_ROOT" = "yes" ]; then
        success "Root login: ENABLED"
    else
        error "Root login: NOT ENABLED"
    fi

    if [ "$FINAL_PASSWORD" = "yes" ]; then
        success "Password login: ENABLED"
    else
        error "Password login: NOT ENABLED"
    fi

    echo

    if [ "$FINAL_ROOT" = "yes" ] && [ "$FINAL_PASSWORD" = "yes" ]; then

        success "Root SSH login is fully configured."

        echo
        safe_read "$(echo -e "  ${YELLOW}Set/change the root password now? [Y/n]:${NC} ")" SET_PASS

        if [[ ! "$SET_PASS" =~ ^[Nn]$ ]]; then
            passwd root
        fi

    else
        error "Root SSH configuration could not be completed."
        return 1
    fi
}

# ---------- HOSTNAME ----------

change_hostname() {

    clear
    box_top
    box_line "HOSTNAME CONFIGURATION"
    box_bottom
    ver_line
    echo

    CURRENT_HOSTNAME=$(hostname)

    info "Current hostname: ${BOLD_CYAN}$CURRENT_HOSTNAME${NC}"
    echo

    safe_read "$(echo -e "  ${YELLOW}Enter new hostname:${NC} ")" NEW_HOSTNAME

    if [ -z "$NEW_HOSTNAME" ]; then
        error "Hostname cannot be empty."
        return 1
    fi

    # Hostname validation
    if ! [[ "$NEW_HOSTNAME" =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ ]]; then
        error "Invalid hostname."
        echo
        echo -e "  ${DIM}Allowed characters:${NC}"
        echo -e "  ${DIM}Letters, numbers, hyphen (-), and dot (.)${NC}"
        return 1
    fi

    if [ "$CURRENT_HOSTNAME" = "$NEW_HOSTNAME" ]; then
        success "Hostname is already '$NEW_HOSTNAME'."
        return 0
    fi

    echo
    progress_bar 3 \
        "Applying hostnamectl" \
        "Updating /etc/hostname" \
        "Updating /etc/hosts"
    echo

    if hostnamectl set-hostname "$NEW_HOSTNAME"; then
        success "Hostname changed."
    else
        error "hostnamectl failed."
        return 1
    fi

    # Ensure /etc/hostname is correct
    if echo "$NEW_HOSTNAME" > /etc/hostname; then
        success "/etc/hostname updated."
    else
        error "Failed to update /etc/hostname."
        return 1
    fi

    # Fix /etc/hosts
    if grep -qE '^127\.0\.1\.1[[:space:]]' /etc/hosts; then

        sed -i \
        "s/^127\.0\.1\.1[[:space:]].*/127.0.1.1    $NEW_HOSTNAME/" \
        /etc/hosts

    else

        echo "127.0.1.1    $NEW_HOSTNAME" >> /etc/hosts

    fi

    success "/etc/hosts updated."

    echo
    success "Hostname successfully changed."
    info "New hostname: ${BOLD_CYAN}$(hostname)${NC}"
}

# ---------- PASSWORD ----------

change_password() {

    clear
    box_top
    box_line "CHANGE PASSWORD"
    box_bottom
    ver_line
    echo

    PASSWORD_LOGIN=$(sshd -T 2>/dev/null | awk '$1=="passwordauthentication" {print $2}')

    if [ "$PASSWORD_LOGIN" != "yes" ]; then
        error "Password authentication is disabled."
        info "Enable ROOT login first (option 1)."
        return 1
    fi

    safe_read "$(echo -e "  ${YELLOW}User to change [root]:${NC} ")" TARGET_USER
    TARGET_USER="${TARGET_USER:-root}"

    if ! id "$TARGET_USER" >/dev/null 2>&1; then
        error "User '$TARGET_USER' does not exist."
        return 1
    fi

    echo
    safe_read "$(echo -e "  ${BOLD_YELLOW}Really change the password for '${TARGET_USER}'? [y/N]:${NC} ")" CONFIRM_PASS

    if [[ ! "$CONFIRM_PASS" =~ ^[Yy]$ ]]; then
        info "Password change cancelled."
        return 1
    fi

    echo
    info "Changing password for ${BOLD}$TARGET_USER${NC}"
    echo

    if passwd "$TARGET_USER"; then
        success "Password for '$TARGET_USER' updated."
    else
        error "Password change failed."
        return 1
    fi
}

# ---------- STATUS ----------

# Memory used / total, e.g. "512 MB / 2048 MB (25%)"
mem_usage() {
    if command -v free >/dev/null 2>&1; then
        free -m | awk '/^Mem:/ { if ($2 > 0) printf "%d MB / %d MB (%.0f%%)", $3, $2, $3*100/$2; else print "unknown" }'
    else
        awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END { if (t > 0) printf "%d MB / %d MB (%.0f%%)", (t-a)/1024, t/1024, (t-a)*100/t; else print "unknown" }' /proc/meminfo 2>/dev/null
    fi
}

# Root filesystem usage, e.g. "12G / 40G (32%)"
disk_usage() {
    df -h / 2>/dev/null | awk 'NR==2 { printf "%s / %s (%s)", $3, $2, $5 }'
}

# Public IP with a short timeout, falls back to a second provider
public_ip() {
    local ip
    ip=$(curl -fsS --max-time 3 https://checkip.amazonaws.com 2>/dev/null | tr -d '[:space:]')
    if [ -z "$ip" ]; then
        ip=$(curl -fsS --max-time 3 https://ifconfig.me 2>/dev/null | tr -d '[:space:]')
    fi
    printf '%s' "${ip:-unavailable}"
}

# Failed SSH password attempts in the last 24 hours
failed_logins_24h() {
    local count
    if command -v journalctl >/dev/null 2>&1; then
        count=$(journalctl -u ssh --since "24 hours ago" 2>/dev/null | grep -ci "failed password")
        if [ -n "$count" ]; then
            printf '%s' "$count"
            return
        fi
    fi
    if [ -r /var/log/btmp ]; then
        lastb 2>/dev/null | sed '/^$/d' | wc -l | tr -d ' '
    else
        printf 'unknown'
    fi
}

show_status() {

    clear
    box_top
    box_line "SYSTEM STATUS"
    box_bottom
    ver_line
    echo

    step "Gathering status..."
    sleep 0.3
    echo

    # --- SYSTEM ---
    echo -e "  ${BOLD_MAGENTA}System${NC}"
    info "Hostname:   ${BOLD}$(hostname)${NC}"

    if [ -r /etc/os-release ]; then
        OS_PRETTY=$(awk -F= '$1=="PRETTY_NAME" {gsub(/^"|"$/, "", $2); print $2; exit}' /etc/os-release)
        info "OS:         ${OS_PRETTY:-unknown}"
    fi

    info "Kernel:     $(uname -r)"

    UPTIME_STR=$(uptime -p 2>/dev/null)
    if [ -n "$UPTIME_STR" ]; then
        info "Uptime:     ${UPTIME_STR#up }"
    fi

    if [ -r /proc/loadavg ]; then
        read -r LOAD_1 LOAD_5 LOAD_15 _ < /proc/loadavg
        info "Load avg:   $LOAD_1, $LOAD_5, $LOAD_15  ($(nproc 2>/dev/null || echo '?') cores)"
    fi

    echo

    # --- RESOURCES ---
    echo -e "  ${BOLD_MAGENTA}Resources${NC}"
    info "Memory:     $(mem_usage)"
    info "Disk (/):   $(disk_usage)"
    echo

    # --- NETWORK ---
    echo -e "  ${BOLD_MAGENTA}Network${NC}"
    PRIVATE_IP=$(hostname -I 2>/dev/null | awk '{for (i=1; i<=NF; i++) if ($i ~ /^[0-9]+\./) {print $i; exit}}')
    [ -z "$PRIVATE_IP" ] && PRIVATE_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
    [ -z "$PRIVATE_IP" ] && PRIVATE_IP=$(hostname -i 2>/dev/null | awk '{print $1}')
    info "Private IP: ${PRIVATE_IP:-unknown}"
    info "Public IP:  $(public_ip)"
    echo

    # --- SSH ---
    ROOT_STATUS=$(sshd -T 2>/dev/null | awk '$1=="permitrootlogin" {print $2}')
    PASSWORD_STATUS=$(sshd -T 2>/dev/null | awk '$1=="passwordauthentication" {print $2}')
    SSH_PORT=$(sshd -T 2>/dev/null | awk '$1=="port" {print $2; exit}')

    echo -e "  ${BOLD_MAGENTA}SSH${NC}"
    info "Port:       ${SSH_PORT:-unknown}"

    if [ "$ROOT_STATUS" = "yes" ]; then
        success "Root login: ENABLED"
    else
        error "Root login: DISABLED"
    fi

    if [ "$PASSWORD_STATUS" = "yes" ]; then
        success "Password login: ENABLED"
    else
        success "Password login: DISABLED"
    fi

    if [ -f /etc/ssh/sshd_config.d/99-root-login.conf ]; then
        info "Root override: 99-root-login.conf present"
    fi

    if sshd -t 2>/dev/null; then
        success "Config check: VALID"
    else
        error "Config check: INVALID"
    fi

    if systemctl is-active --quiet ssh 2>/dev/null || systemctl is-active --quiet sshd 2>/dev/null; then
        success "SSH service: RUNNING"
    else
        error "SSH service: NOT RUNNING"
    fi

    FAILED=$(failed_logins_24h)
    if [ "$FAILED" = "0" ]; then
        success "Failed logins (24h): 0"
    elif [ "$FAILED" = "unknown" ]; then
        info "Failed logins (24h): unknown"
    else
        warning "Failed logins (24h): $FAILED"
    fi

    if [ -n "$SSH_PORT" ] && command -v ss >/dev/null 2>&1; then
        SSH_LISTEN=$(ss -tlnH 2>/dev/null | awk -v port="$SSH_PORT" '{ n=split($4, a, ":"); if (a[n] == port) f=1 } END { print (f ? "yes" : "not detected") }')
        info "Listening (SSH):    $SSH_LISTEN"
    fi

    echo

    # --- SESSIONS ---
    echo -e "  ${BOLD_MAGENTA}Sessions${NC}"
    SESSION_COUNT=$(who 2>/dev/null | wc -l | tr -d ' ')
    SESSION_USERS=$(who 2>/dev/null | awk '{print $1}' | sort -u | paste -sd, -)
    if [ "$SESSION_COUNT" -gt 0 ]; then
        info "Logged in:  $SESSION_COUNT session(s)${SESSION_USERS:+ ($SESSION_USERS)}"
    else
        info "Logged in:  0 sessions"
    fi

    echo
}

# ---------- UTILS ----------

# Five newest Node.js major versions, with an offline fallback
get_node_majors() {
    local versions
    versions=$(curl -fsSL --connect-timeout 5 --max-time 10 https://nodejs.org/dist/index.json 2>/dev/null \
        | grep -o '"version":"v[0-9]*' \
        | sed 's/"version":"v//' \
        | awk '!seen[$1]++' \
        | head -5)

    if [ -z "$versions" ]; then
        versions=$(printf '24\n22\n20\n18\n16')
    fi

    printf '%s\n' "$versions"
}

install_nodejs() {
    local versions=()
    local v choice major setup_url setup_file

    clear
    box_top
    box_line "UTILS / NODE.JS"
    box_bottom
    ver_line
    echo

    if ! command -v curl >/dev/null 2>&1; then
        error "curl is required to install Node.js."
        return 1
    fi

    if command -v node >/dev/null 2>&1; then
        info "Installed: node $(node -v 2>/dev/null), npm $(npm -v 2>/dev/null || echo '?')"
        echo
    fi

    step "Fetching available Node.js versions..."
    sleep 0.3

    while IFS= read -r v; do
        [ -n "$v" ] && versions+=("$v")
    done <<< "$(get_node_majors)"

    if [ "${#versions[@]}" -eq 0 ]; then
        error "Could not determine available Node.js versions."
        return 1
    fi

    echo
    for v in "${!versions[@]}"; do
        echo -e "  ${BOLD_CYAN}$((v + 1))${NC}) Node.js ${versions[$v]}.x"
    done
    echo -e "  ${BOLD_RED}0${NC}) Back"
    echo

    safe_read "$(echo -e "  ${YELLOW}Select a Node.js version [0-${#versions[@]}]:${NC} ")" choice

    if ! [[ "$choice" =~ ^[0-9]+$ ]]; then
        error "Invalid option."
        return 1
    fi

    if [ "$choice" -eq 0 ]; then
        return 0
    fi

    if [ "$choice" -lt 1 ] || [ "$choice" -gt "${#versions[@]}" ]; then
        error "Invalid option."
        return 1
    fi

    major="${versions[$((choice - 1))]}"
    echo
    info "Selected Node.js ${major}.x"

    safe_read "$(echo -e "  ${BOLD_YELLOW}Install Node.js ${major}.x and npm now? [y/N]:${NC} ")" CONFIRM_INSTALL

    if [[ ! "$CONFIRM_INSTALL" =~ ^[Yy]$ ]]; then
        info "Installation cancelled."
        return 1
    fi

    setup_url="https://deb.nodesource.com/setup_${major}.x"
    setup_file="/tmp/nodesource_setup_${major}.sh"

    echo
    step "Downloading NodeSource setup for ${major}.x..."

    if ! curl -fsSL --connect-timeout 5 --max-time 30 "$setup_url" -o "$setup_file"; then
        error "Failed to download the NodeSource setup script."
        rm -f "$setup_file"
        return 1
    fi

    success "Downloaded NodeSource setup script."

    step "Running NodeSource setup..."
    if ! bash "$setup_file"; then
        error "NodeSource setup failed."
        return 1
    fi

    step "Installing nodejs (includes npm)..."

    if command -v apt-get >/dev/null 2>&1; then
        DEBIAN_FRONTEND=noninteractive apt-get install -y nodejs
    elif command -v dnf >/dev/null 2>&1; then
        dnf install -y nodejs
    elif command -v yum >/dev/null 2>&1; then
        yum install -y nodejs
    else
        error "No supported package manager found (apt/dnf/yum)."
        return 1
    fi

    echo

    if command -v node >/dev/null 2>&1; then
        success "Installed: node $(node -v), npm $(npm -v 2>/dev/null || echo '?')"
    else
        error "Installation finished but node was not found."
        return 1
    fi
}

utils_menu() {
    local util_choice

    while true; do

        clear
        box_top
        box_line "UTILS"
        box_bottom
        ver_line
        echo

        echo -e "  ${BOLD_CYAN}1${NC}) Install Node.js + npm"
        echo -e "  ${BOLD_RED}0${NC}) Back"
        echo
        separator
        promo_line
        echo

        safe_read "$(echo -e "  ${YELLOW}Select an option [0-1]:${NC} ")" util_choice

        case "$util_choice" in
            1)
                install_nodejs
                pause_screen
                ;;
            0)
                return 0
                ;;
            *)
                error "Invalid option."
                sleep 1
                ;;
        esac

    done
}

# ---------- EXIT ----------

# Shared exit flow: menu option 0 and Ctrl+C both land here
exit_panel() {
    trap - INT TERM
    clear
    progress_bar 3 "Cleaning up" "Closing SSH checks" "Goodbye"
    echo
    success "Exiting AWS VPS Setup Panel."
    promo_banner
    ver_line
    echo
    exit 0
}

trap 'exit_panel' INT TERM

# ---------- MAIN MENU ----------

splash_screen

while true; do

    clear

    box_top
    box_line "AWS VPS SETUP PANEL"
    box_bottom
    ver_line
    echo
    echo -e "  ${DIM}Hostname:${NC} ${BOLD}$(hostname)${NC}"
    echo

    ROOT_STATUS=$(sshd -T 2>/dev/null | awk '$1=="permitrootlogin" {print $2}')
    PASSWORD_STATUS=$(sshd -T 2>/dev/null | awk '$1=="passwordauthentication" {print $2}')

    if [ "$ROOT_STATUS" = "yes" ] && [ "$PASSWORD_STATUS" = "yes" ]; then
        success "Root SSH Login: ENABLED"
    else
        warning "Root SSH Login: NOT FULLY ENABLED"
    fi

    echo
    separator
    echo
    echo -e "  ${BOLD_CYAN}1${NC}) Enable ROOT Login"
    echo -e "  ${BOLD_CYAN}2${NC}) Change HOSTNAME"
    echo -e "  ${BOLD_CYAN}3${NC}) ROOT Login + HOSTNAME"
    echo -e "  ${BOLD_CYAN}4${NC}) Show Status"

    if [ "$PASSWORD_STATUS" = "yes" ]; then
        echo -e "  ${BOLD_CYAN}5${NC}) Change Password"
    fi

    echo -e "  ${BOLD_CYAN}6${NC}) Utils"
    MAX_OPTION="6"
    echo -e "  ${BOLD_RED}0${NC}) Exit"
    echo
    separator
    ver_line
    promo_line
    echo

    safe_read "$(echo -e "  ${YELLOW}Select an option [0-${MAX_OPTION}]:${NC} ")" OPTION

    case "$OPTION" in

        1)
            enable_root
            pause_screen
            ;;

        2)
            change_hostname
            pause_screen
            ;;

        3)
            enable_root
            echo
            change_hostname
            pause_screen
            ;;

        4)
            show_status
            pause_screen
            ;;

        5)
            change_password
            pause_screen
            ;;

        6)
            utils_menu
            ;;

        0)
            exit_panel
            ;;

        *)
            error "Invalid option."
            sleep 1.2
            ;;

    esac

done
