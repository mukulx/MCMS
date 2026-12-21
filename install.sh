#!/data/data/com.termux/files/usr/bin/bash
# MCMS installer for Termux - https://github.com/mukulx/MCMS
#
#   curl -sL https://raw.githubusercontent.com/mukulx/MCMS/main/install.sh -o install.sh && bash install.sh

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'
BOLD='\033[1m'; DIM='\033[2m'; NC='\033[0m'

MCMS_RAW="https://raw.githubusercontent.com/mukulx/MCMS/main/mcms.sh"
LOG="$HOME/.mcms-install.log"
: > "$LOG"

ok()   { echo -e "  ${GREEN}✓${NC} $1"; }
fail() { echo -e "  ${RED}✗${NC} $1"; echo -e "  ${DIM}Details: $LOG${NC}"; exit 1; }
step() { echo -e "\n${CYAN}${BOLD}[$1/3]${NC} ${BOLD}$2${NC}"; }

# spin "message" command... - quiet command with a spinner, output to $LOG
spin() {
    local msg=$1; shift
    "$@" >>"$LOG" 2>&1 &
    local pid=$! i=0 frames='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏'
    while kill -0 "$pid" 2>/dev/null; do
        printf "\r  ${CYAN}%s${NC} %s" "${frames:i++%${#frames}:1}" "$msg"
        sleep 0.1
    done
    wait "$pid"; local rc=$?
    if [ $rc -eq 0 ]; then printf "\r  ${GREEN}✓${NC} %s\033[K\n" "$msg"
    else printf "\r  ${RED}✗${NC} %s\033[K\n" "$msg"; fi
    return $rc
}

clear
echo -e "${GREEN}${BOLD}"
echo "   ███╗   ███╗ ██████╗███╗   ███╗███████╗"
echo "   ████╗ ████║██╔════╝████╗ ████║██╔════╝"
echo "   ██╔████╔██║██║     ██╔████╔██║███████╗"
echo "   ██║╚██╔╝██║██║     ██║╚██╔╝██║╚════██║"
echo "   ██║ ╚═╝ ██║╚██████╗██║ ╚═╝ ██║███████║"
echo "   ╚═╝     ╚═╝ ╚═════╝╚═╝     ╚═╝╚══════╝"
echo -e "${NC}${DIM}   Minecraft Mobile Server · Termux installer${NC}"

if [ ! -d "/data/data/com.termux" ] || [ -z "$PREFIX" ]; then
    echo ""
    echo -e "  ${RED}✗${NC} This installer is for Termux on Android."
    echo -e "    Get Termux from F-Droid: ${CYAN}https://f-droid.org/packages/com.termux/${NC}"
    echo -e "    On normal Linux, just download and run ${CYAN}mcms.sh${NC}."
    exit 1
fi

# Step 1: update Termux (quietly, with -o to keep existing config files)
step 1 "Updating Termux"
spin "Updating packages (can take a few minutes)" bash -c \
    'yes | pkg upgrade -y -o Dpkg::Options::=--force-confold' || \
    echo -e "  ${YELLOW}!${NC} Update had problems, continuing ${DIM}(try 'termux-change-repo' if downloads fail)${NC}"
spin "Installing curl" pkg install -y curl || fail "Could not install curl"

# Step 2: choose environment
step 2 "Where should the server run?"
echo ""
echo -e "  ${GREEN}${BOLD}1${NC}  Termux directly      ${DIM}fastest, smallest${NC}  ${YELLOW}[recommended]${NC}"
echo -e "  ${GREEN}${BOLD}2${NC}  Ubuntu (proot)       ${DIM}full Linux, slower${NC}"
echo -e "  ${GREEN}${BOLD}3${NC}  Debian (proot)       ${DIM}full Linux, slower${NC}"
echo ""
read -rp "  Select [1]: " choice </dev/tty
case $choice in
    2) DISTRO="ubuntu" ;;
    3) DISTRO="debian" ;;
    *) DISTRO="" ;;
esac

# Step 3: install
if [ -z "$DISTRO" ]; then
    step 3 "Installing MCMS"
    mkdir -p "$HOME/mcms"
    spin "Downloading mcms.sh" curl -fsSL "$MCMS_RAW" -o "$HOME/mcms/mcms.sh" || fail "Download failed"
    chmod +x "$HOME/mcms/mcms.sh"
    # 'mcms' command from anywhere
    printf '#!%s/bin/bash\ncd "$HOME/mcms" && exec ./mcms.sh "$@"\n' "$PREFIX" > "$PREFIX/bin/mcms"
    chmod +x "$PREFIX/bin/mcms"
    ok "Installed to ~/mcms"
    echo ""
    echo -e "  ${GREEN}${BOLD}All done!${NC} Next time just type ${CYAN}${BOLD}mcms${NC}"
    echo ""
    sleep 1
    cd "$HOME/mcms" && exec ./mcms.sh </dev/tty
fi

step 3 "Installing ${DISTRO^}"
spin "Installing proot-distro" pkg install -y proot-distro || fail "Could not install proot-distro"
if [ -d "$PREFIX/var/lib/proot-distro/installed-rootfs/$DISTRO" ]; then
    ok "${DISTRO^} already installed"
else
    spin "Downloading ${DISTRO^} (a few hundred MB)" proot-distro install "$DISTRO" || fail "Could not install $DISTRO"
fi

spin "Setting up MCMS inside ${DISTRO^}" proot-distro login "$DISTRO" -- bash -c "
    apt-get update -y && apt-get install -y curl ca-certificates &&
    mkdir -p ~/mcms && curl -fsSL '$MCMS_RAW' -o ~/mcms/mcms.sh && chmod +x ~/mcms/mcms.sh
" || fail "Could not download mcms.sh inside $DISTRO"

# 'mcms' command in Termux that logs into the distro and opens MCMS
printf '#!%s/bin/bash\nexec proot-distro login %s -- bash -c '"'"'cd ~/mcms && ./mcms.sh "$@"'"'"' mcms "$@"\n' \
    "$PREFIX" "$DISTRO" > "$PREFIX/bin/mcms"
chmod +x "$PREFIX/bin/mcms"
ok "Installed"

echo ""
echo -e "  ${GREEN}${BOLD}All done!${NC} Next time just type ${CYAN}${BOLD}mcms${NC} in Termux"
echo ""
sleep 1
exec "$PREFIX/bin/mcms" </dev/tty
