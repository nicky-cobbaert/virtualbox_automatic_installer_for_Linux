#!/bin/bash

# VirtualBox Installeer Script - Detecteert package manager and installeert VirtualBox-7.1
# Door Nicky Cobbaert


set -e  # Exit on error for safety

VBOX_VERSION="7.1"  # Stable version; update as needed
KEY_URL="https://www.virtualbox.org/download/oracle_vbox_2016.asc"
REPO_KEYRING="/usr/share/keyrings/oracle-virtualbox-2016.gpg"

# Function to detect distro and codename (for Debian/Ubuntu only)
detect_distro() {
    if [ -f /etc/os-release ]; then #-f kijkt of het bestand bestaat
        . /etc/os-release
        DISTRO="$ID"
        CODENAME="$VERSION_CODENAME"
        # Determine base for derivatives
        if [ -n "$ID_LIKE" ] && echo "$ID_LIKE" | grep -q "ubuntu"; then
            DISTRO_BASE="ubuntu"
        elif [ -n "$ID_LIKE" ] && echo "$ID_LIKE" | grep -q "debian"; then
            DISTRO_BASE="debian"
        else
            DISTRO_BASE="$DISTRO"
        fi
    else
        echo "Error: /etc/os-release not found. Can't determine distribution."
        exit 1
    fi

    # Validate for Debian branch
    case "$DISTRO_BASE" in
        "debian"|"ubuntu")
            REPO_CODENAME="$CODENAME"
            ;;
        *)
            echo "Error: Unsupported base distribution '$DISTRO_BASE'. Only Debian or Ubuntu-based distros supported for this path."
            exit 1
            ;;
    esac
    echo "Detected distro: $DISTRO_BASE ($REPO_CODENAME)"
}

# Function to install VirtualBox on Debian-based systems
install_debian() {
    echo "Installing VirtualBox on Debian-based system via apt."
    detect_distro

    sudo apt install wget -y
    # Import GPG key
    sudo wget -qO- "$KEY_URL" | sudo gpg --yes --dearmor --output "$REPO_KEYRING"

    # Add repo to sources.list.d
    echo "deb [arch=amd64 signed-by=$REPO_KEYRING] https://download.virtualbox.org/virtualbox/debian $REPO_CODENAME contrib" | \
        sudo tee /etc/apt/sources.list.d/virtualbox.list > /dev/null

    # Update and install
    sudo apt update -y
    sudo apt install -y "virtualbox-$VBOX_VERSION"
    sudo usermod -aG vboxusers "$USER"


    echo "VirtualBox installed. Log out and back in for group changes."

}

# Function to install on Red Hat/Fedora (dnf/yum)
install_redhat() {
    echo "Installing VirtualBox on Red Hat-based system."
    local PM="dnf"  # Default to dnf
    if command -v yum >/dev/null 2>&1; then
        PM="yum"
    fi

    # Import GPG key (use pub for RPM)
    sudo rpm --import "$KEY_URL"

    # Add repo
    sudo tee /etc/yum.repos.d/virtualbox.repo > /dev/null << EOF
[virtualbox]
name=Oracle Linux / RHEL / CentOS - \$basearch - VirtualBox
baseurl=https://download.virtualbox.org/virtualbox/rpm/el/\$releasever/\$basearch
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$KEY_URL
EOF

    # Refresh and install
    sudo "$PM" check-update
    sudo "$PM" install -y "VirtualBox-$VBOX_VERSION"
    sudo usermod -aG vboxusers "$USER"
    echo "VirtualBox installed. Log out and back in for group changes."
}

# Function to install on openSUSE (zypper)
install_opensuse() {
    echo "Installing VirtualBox on openSUSE via zypper."
    # Get release for repo
    local RELEASE=$(grep '^VERSION_ID=' /etc/os-release | cut -d '"' -f 2 | cut -d '.' -f 1)

    # Import GPG key
    sudo rpm --import "$KEY_URL"

    # Add repo
    sudo zypper addrepo -f "https://download.virtualbox.org/virtualbox/rpm/opensuse/$RELEASE/x86_64/" virtualbox
    sudo zypper --gpg-auto-import-keys refresh

    # Install
    sudo zypper install -y "VirtualBox-$VBOX_VERSION"
    sudo usermod -aG vboxusers "$USER"
    echo "VirtualBox installed. Log out and back in for group changes."
}

# Function to install on Arch (pacman)
install_arch() {
    echo "Installing VirtualBox on Arch via pacman."
    sudo pacman -Sy --noconfirm linux-headers  # Needed for modules
    sudo pacman -Sy --noconfirm virtualbox
    sudo modprobe vboxdrv
    sudo usermod -aG vboxusers "$USER"
    echo "VirtualBox installed. Log out and back in for group changes."
}

# Function to install on Fedora Silverblue (rpm-ostree)
install_silverblue() {
    echo "Installing VirtualBox on Silverblue via rpm-ostree (requires reboot)."
    # Import key (rpm-ostree handles it)
    wget -q "$KEY_URL" -O- | sudo rpm-ostree --import -

    # Layer the package (add repo implicitly via install)
    sudo rpm-ostree install "VirtualBox-$VBOX_VERSION"
    echo "Reboot to apply changes."
    sudo usermod -aG vboxusers "$USER"
    echo "VirtualBox layered. Reboot for full effect."
}

# Function to install on Gentoo (emerge)
install_gentoo() {
    echo "Installing VirtualBox on Gentoo via emerge."
    sudo emerge -av app-emulation/virtualbox
    sudo usermod -aG vboxusers "$USER"
    echo "VirtualBox installed. Log out and back in for group changes."
}

# Function to install on NixOS (nix-env)
install_nix() {
    echo "Installing VirtualBox on Nix via nix-env."
    nix-env -iA nixpkgs.virtualbox
    sudo usermod -aG vboxusers "$USER"
    echo "VirtualBox installed. Log out and back in for group changes."
}

# Function for unknown distro: Universal .run installer
install_universal() {
    echo "Unknown package manager. Falling back to official .run installer."
    local RUN_URL="https://download.virtualbox.org/virtualbox/$VBOX_VERSION/VirtualBox-${VBOX_VERSION}-$(date +%Y%m%d)-Linux_amd64.run"  # Approximate; check Oracle for exact
    wget "$RUN_URL"
    chmod +x "VirtualBox-${VBOX_VERSION}-*.run"
    sudo ./"VirtualBox-${VBOX_VERSION}-*.run" --nox11  # Non-interactive
    sudo usermod -aG vboxusers "$USER"
    echo "VirtualBox installed via .run. Log out and back in for group changes."
    rm "VirtualBox-${VBOX_VERSION}-*.run"  # Cleanup
}

# Main detection and dispatch
echo "Detecting package manager..."

if command -v apt >/dev/null 2>&1 || command -v aptitude >/dev/null 2>&1; then
    PACKAGE_MANAGER="debian"
    PKG_TYPE=".deb"
    echo "Debian-based system detected (apt/aptitude). Supports .deb."
    install_debian

elif command -v dnf >/dev/null 2>&1 || command -v yum >/dev/null 2>&1; then
    PACKAGE_MANAGER="redhat"
    PKG_TYPE=".rpm"
    echo "Red Hat-based system detected (dnf/yum). Supports .rpm."
    install_redhat

elif command -v zypper >/dev/null 2>&1; then
    PACKAGE_MANAGER="opensuse"
    PKG_TYPE=".rpm"
    echo "openSUSE detected (zypper). Supports .rpm."
    install_opensuse

elif command -v pacman >/dev/null 2>&1; then
    PACKAGE_MANAGER="arch"
    PKG_TYPE=".pkg.tar.zst"
    echo "Arch-based system detected (pacman)."
    install_arch

elif command -v rpm-ostree >/dev/null 2>&1; then
    PACKAGE_MANAGER="silverblue"
    PKG_TYPE=".rpm (atomic)"
    echo "Silverblue/atomic detected (rpm-ostree)."
    install_silverblue

elif command -v emerge >/dev/null 2>&1; then
    PACKAGE_MANAGER="gentoo"
    PKG_TYPE="ebuild"
    echo "Gentoo detected (emerge)."
    install_gentoo

elif command -v nix-env >/dev/null 2>&1; then
    PACKAGE_MANAGER="nix"
    PKG_TYPE=".nix"
    echo "Nix detected (nix-env)."
    install_nix

else
    PACKAGE_MANAGER="unknown"
    PKG_TYPE="unknown"
    echo "Unknown system. Using universal installer."
    install_universal
fi

        # Check for KVM modules and disable them to avoid VMX root mode conflict
    if lsmod | grep -q "kvm"; then
        echo "KVM modules detected, disabling to allow VirtualBox to run..."
        sudo modprobe -r kvm_intel 2>/dev/null || true
        sudo modprobe -r kvm_amd 2>/dev/null || true
        sudo modprobe -r kvm 2>/dev/null || true
    else
        echo "No KVM modules detected, VirtualBox should run smoothly."
    fi
    # Ensure VirtualBox kernel modules are loaded
    sudo modprobe vboxdrv 2>/dev/null || echo "Warning: Failed to load vboxdrv module. Check kernel modules."

    # Make KVM blacklist permanent to avoid VMX root mode conflict on reboot
    if [ -f /etc/modprobe.d/blacklist.conf ]; then
        if ! grep -Fx "blacklist kvm" /etc/modprobe.d/blacklist.conf >/dev/null; then
            echo "blacklist kvm" | sudo tee -a /etc/modprobe.d/blacklist.conf
            echo "blacklist kvm_intel" | sudo tee -a /etc/modprobe.d/blacklist.conf
            echo "blacklist kvm_amd" | sudo tee -a /etc/modprobe.d/blacklist.conf
            sudo update-initramfs -u
            echo "KVM modules blacklisted permanently. Reboot to apply."
        else
            echo "KVM modules already blacklisted."
        fi
    else
        echo "blacklist kvm" | sudo tee /etc/modprobe.d/blacklist.conf
        echo "blacklist kvm_intel" | sudo tee /etc/modprobe.d/blacklist.conf
        echo "blacklist kvm_amd" | sudo tee -a /etc/modprobe.d/blacklist.conf
        sudo update-initramfs -u
        echo "Created blacklist.conf and blacklisted KVM modules. Reboot to apply."
    fi


echo "Installation complete. Checkpoint: PACKAGE_MANAGER=$PACKAGE_MANAGER, PKG_TYPE=$PKG_TYPE"
