

#!/bin/bash
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive

# ==================================================
# STEP 0: CONFIGURATION
# ==================================================

# Select: new OR old
#
# new = New EC2 + New EBS volume
# old = New EC2 + Existing Jenkins EBS volume

EBS_MODE="old"

# Check actual device using lsblk -f.
# Use the partition path if the filesystem is on a partition.

EBS_DEVICE="/dev/nvme1n1"

JENKINS_HOME_DIR="/var/lib/jenkins"

FILESYSTEM="ext4"

# Jenkins repository key
JENKINS_KEY_URL="https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key"

# ==================================================
# STEP 1: ROOT PRIVILEGE CHECK
# ==================================================

if [ "$EUID" -ne 0 ]; then
    echo "ERROR: Run this script as root."
    exit 1
fi

if [[ "$EBS_MODE" != "new" && "$EBS_MODE" != "old" ]]; then
    echo "ERROR: EBS_MODE must be new or old."
    exit 1
fi

echo "=========================================="
echo "JENKINS EBS INSTALLATION"
echo "=========================================="

echo "Selected mode: $EBS_MODE"
echo "EBS device: $EBS_DEVICE"
echo "Jenkins home: $JENKINS_HOME_DIR"

# ==================================================
# STEP 2: INSTALL SYSTEM DEPENDENCIES
# ==================================================

apt-get update

apt-get install -y \
    wget \
    git \
    fontconfig \
    openjdk-21-jre \
    util-linux \
    e2fsprogs

java -version

# ==================================================
# STEP 3: CONFIGURE JENKINS REPOSITORY
# ==================================================

mkdir -p /etc/apt/keyrings

wget -O /etc/apt/keyrings/jenkins-keyring.asc \
    "$JENKINS_KEY_URL"

echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" \
    > /etc/apt/sources.list.d/jenkins.list

apt-get update

# ==================================================
# STEP 4: VERIFY EBS DEVICE
# ==================================================

if [ ! -b "$EBS_DEVICE" ]; then
    echo "ERROR: EBS device not found."
    lsblk -f
    exit 1
fi

echo "EBS device detected:"
lsblk -f "$EBS_DEVICE"

# ==================================================
# STEP 5: VERIFY EBS MOUNT STATUS
# ==================================================

OTHER_MOUNT=$(findmnt -rn -S "$EBS_DEVICE" -o TARGET || true)

if [ -n "$OTHER_MOUNT" ]; then

    if [ "$OTHER_MOUNT" != "$JENKINS_HOME_DIR" ]; then
        echo "ERROR: EBS is mounted elsewhere."
        echo "$OTHER_MOUNT"
        exit 1
    fi

fi

# ==================================================
# STEP 6: HANDLE NEW OR OLD EBS VOLUME
# ==================================================

FS_TYPE=$(blkid -o value -s TYPE "$EBS_DEVICE" || true)

if [ "$EBS_MODE" = "new" ]; then

    echo "=========================================="
    echo "NEW EBS MODE"
    echo "=========================================="

    # Never format a device with an existing filesystem

    if [ -n "$FS_TYPE" ]; then
        echo "ERROR: Filesystem already exists: $FS_TYPE"
        echo "New mode requires a verified blank volume."
        echo "Refusing to format."
        exit 1
    fi

    # Check for partitions

    DEVICE_COUNT=$(lsblk -nrpo NAME "$EBS_DEVICE" | wc -l)

    if [ "$DEVICE_COUNT" -ne 1 ]; then
        echo "ERROR: Device contains partitions."
        lsblk -f "$EBS_DEVICE"
        exit 1
    fi

    # Check existing disk signatures

    SIGNATURES=$(wipefs -n "$EBS_DEVICE")

    if [ -n "$SIGNATURES" ]; then
        echo "ERROR: Existing disk signatures detected."
        echo "$SIGNATURES"
        exit 1
    fi

    # Explicit formatting confirmation

    echo "WARNING: This operation will format:"
    echo "$EBS_DEVICE"
    echo "ALL DATA ON THIS DEVICE WILL BE DESTROYED."

    read -r -p "Type FORMAT to continue: " CONFIRMATION

    if [ "$CONFIRMATION" != "FORMAT" ]; then
        echo "Formatting cancelled."
        exit 1
    fi

    # Create filesystem

    echo "Creating ext4 filesystem..."

    mkfs.ext4 "$EBS_DEVICE"

    echo "New EBS filesystem created."

elif [ "$EBS_MODE" = "old" ]; then

    echo "=========================================="
    echo "EXISTING EBS MODE"
    echo "=========================================="

    # Existing EBS must already contain ext4

    if [ -z "$FS_TYPE" ]; then
        echo "ERROR: No filesystem detected."
        echo "Existing EBS will NEVER be formatted."
        exit 1
    fi

    if [ "$FS_TYPE" != "$FILESYSTEM" ]; then
        echo "ERROR: Expected ext4 filesystem."
        echo "Detected: $FS_TYPE"
        exit 1
    fi

    echo "Existing ext4 filesystem verified."
    echo "Formatting is completely disabled."

fi

# ==================================================
# STEP 7: VERIFY FILESYSTEM UUID
# ==================================================

EBS_UUID=$(blkid -s UUID -o value "$EBS_DEVICE")

if [ -z "$EBS_UUID" ]; then
    echo "ERROR: EBS UUID not found."
    exit 1
fi

echo "EBS UUID: $EBS_UUID"

# ==================================================
# STEP 8: PREPARE JENKINS HOME
# ==================================================

mkdir -p "$JENKINS_HOME_DIR"

if mountpoint -q "$JENKINS_HOME_DIR"; then

    MOUNTED_UUID=$(findmnt -n -o UUID \
        --target "$JENKINS_HOME_DIR")

    if [ "$MOUNTED_UUID" != "$EBS_UUID" ]; then
        echo "ERROR: Wrong volume mounted."
        exit 1
    fi

else

    if [ -n "$(ls -A "$JENKINS_HOME_DIR")" ]; then
        echo "ERROR: Jenkins home contains existing data."
        echo "Refusing to hide existing data."
        exit 1
    fi

fi

# ==================================================
# STEP 9: PREVENT JENKINS AUTO-START DURING INSTALL
# ==================================================

# Jenkins must not start before EBS is mounted.

INITIAL_SERVICE_STATE=$(systemctl is-enabled jenkins.service 2>/dev/null || true)

MASKED_BY_SCRIPT="false"

if [ "$INITIAL_SERVICE_STATE" != "masked" ]; then

    systemctl mask jenkins.service

    MASKED_BY_SCRIPT="true"

fi

# ==================================================
# STEP 10: INSTALL JENKINS
# ==================================================

apt-get install -y jenkins

systemctl daemon-reload

# ==================================================
# STEP 11: VERIFY JENKINS SERVICE USER
# ==================================================

if ! id jenkins >/dev/null 2>&1; then
    echo "ERROR: Jenkins user not found."
    exit 1
fi

JENKINS_UID=$(id -u jenkins)
JENKINS_GID=$(id -g jenkins)

echo "Jenkins UID: $JENKINS_UID"
echo "Jenkins GID: $JENKINS_GID"

# ==================================================
# STEP 12: VERIFY JENKINS HOME DIRECTORY
# ==================================================

if mountpoint -q "$JENKINS_HOME_DIR"; then

    echo "Jenkins home is already mounted."

else

    if [ -n "$(ls -A "$JENKINS_HOME_DIR")" ]; then
        echo "ERROR: Jenkins home contains data."
        echo "Refusing to mount over existing files."
        exit 1
    fi

    echo "Mounting EBS volume..."

    mount "$EBS_DEVICE" "$JENKINS_HOME_DIR"

fi

# ==================================================
# STEP 13: VERIFY MOUNTED EBS VOLUME
# ==================================================

if ! mountpoint -q "$JENKINS_HOME_DIR"; then
    echo "ERROR: EBS mount failed."
    exit 1
fi

MOUNTED_UUID=$(findmnt -n -o UUID \
    --target "$JENKINS_HOME_DIR")

if [ "$MOUNTED_UUID" != "$EBS_UUID" ]; then
    echo "ERROR: Mounted volume UUID mismatch."
    exit 1
fi

findmnt --target "$JENKINS_HOME_DIR"

# ==================================================
# STEP 14: HANDLE JENKINS OWNERSHIP
# ==================================================

if [ "$EBS_MODE" = "new" ]; then

    echo "Initializing new Jenkins home..."

    chown jenkins:jenkins "$JENKINS_HOME_DIR"

    chmod 755 "$JENKINS_HOME_DIR"

elif [ "$EBS_MODE" = "old" ]; then

    echo "Verifying existing Jenkins data..."

    if [ ! -f "$JENKINS_HOME_DIR/config.xml" ]; then
        echo "ERROR: Existing Jenkins config.xml not found."
        exit 1
    fi

    if [ ! -d "$JENKINS_HOME_DIR/jobs" ]; then
        echo "ERROR: Existing Jenkins jobs directory not found."
        exit 1
    fi

    # Compare numeric ownership.
    # Do not recursively change ownership of existing data.

    EBS_UID=$(stat -c '%u' "$JENKINS_HOME_DIR")
    EBS_GID=$(stat -c '%g' "$JENKINS_HOME_DIR")

    if [ "$EBS_UID" != "$JENKINS_UID" ] || \
       [ "$EBS_GID" != "$JENKINS_GID" ]; then

        echo "ERROR: Jenkins UID/GID mismatch."
        echo "EBS ownership: $EBS_UID:$EBS_GID"
        echo "New server Jenkins: $JENKINS_UID:$JENKINS_GID"
        echo "Investigate ownership before starting Jenkins."
        exit 1

    fi

    echo "Existing Jenkins ownership verified."

fi

# ==================================================
# STEP 15: CONFIGURE /etc/fstab
# ==================================================

FSTAB_ENTRY=$(awk -v target="$JENKINS_HOME_DIR" \
    '$1 !~ /^#/ && $2 == target {print; exit}' /etc/fstab)

if [ -n "$FSTAB_ENTRY" ]; then

    FSTAB_SOURCE=$(echo "$FSTAB_ENTRY" | awk '{print $1}')
    FSTAB_TYPE=$(echo "$FSTAB_ENTRY" | awk '{print $3}')

    if [ "$FSTAB_SOURCE" != "UUID=$EBS_UUID" ] || \
       [ "$FSTAB_TYPE" != "$FILESYSTEM" ]; then

        echo "ERROR: Conflicting fstab entry."
        echo "$FSTAB_ENTRY"
        exit 1

    fi

    echo "Correct fstab entry already exists."

else

    echo "Backing up /etc/fstab..."

    cp -a /etc/fstab /etc/fstab.bak

    echo "Adding EBS volume to fstab..."

    echo "UUID=$EBS_UUID $JENKINS_HOME_DIR $FILESYSTEM defaults,nofail 0 2" \
        >> /etc/fstab

fi

# ==================================================
# STEP 16: CONFIGURE SYSTEMD MOUNT DEPENDENCY
# ==================================================

JENKINS_OVERRIDE_DIR="/etc/systemd/system/jenkins.service.d"

mkdir -p "$JENKINS_OVERRIDE_DIR"

cat > "$JENKINS_OVERRIDE_DIR/override.conf" <<EOF
[Unit]
RequiresMountsFor=$JENKINS_HOME_DIR
EOF

systemctl daemon-reload

# ==================================================
# STEP 17: VERIFY FSTAB AND MOUNT
# ==================================================

findmnt --verify --verbose

mount -a

if ! mountpoint -q "$JENKINS_HOME_DIR"; then
    echo "ERROR: Jenkins EBS volume is not mounted."
    exit 1
fi

MOUNTED_UUID=$(findmnt -n -o UUID \
    --target "$JENKINS_HOME_DIR")

if [ "$MOUNTED_UUID" != "$EBS_UUID" ]; then
    echo "ERROR: Final EBS UUID verification failed."
    exit 1
fi

echo "EBS mount verification successful."

# ==================================================
# STEP 18: RESTORE JENKINS SERVICE
# ==================================================

if [ "$MASKED_BY_SCRIPT" = "true" ]; then

    systemctl unmask jenkins.service

fi

systemctl daemon-reload

# ==================================================
# STEP 19: ENABLE AND START JENKINS
# ==================================================

systemctl enable jenkins

systemctl start jenkins

# ==================================================
# STEP 20: VERIFY JENKINS SERVICE
# ==================================================

systemctl status jenkins --no-pager

if [ "$(systemctl is-active jenkins)" != "active" ]; then
    echo "ERROR: Jenkins service is not active."
    exit 1
fi

if [ "$(systemctl is-enabled jenkins)" != "enabled" ]; then
    echo "ERROR: Jenkins service is not enabled."
    exit 1
fi

# ==================================================
# STEP 21: FINAL VERIFICATION
# ==================================================

echo "=========================================="
echo "JENKINS INSTALLATION COMPLETED"
echo "=========================================="

echo "Mode: $EBS_MODE"
echo "EBS Device: $EBS_DEVICE"
echo "EBS UUID: $EBS_UUID"
echo "Jenkins Home: $JENKINS_HOME_DIR"

echo ""
echo "EBS Mount:"
findmnt --target "$JENKINS_HOME_DIR"

echo ""
echo "Jenkins Status:"
systemctl is-active jenkins

echo ""
echo "Jenkins Enabled:"
systemctl is-enabled jenkins

echo "=========================================="




================================================================================

Verifcation after jenkins installation:
=======================================

Scenario 1: New Server + Existing EBS ( Jenkins already installed)
------------------------------------------------------------------

lsblk -f

findmnt /var/lib/jenkins

df -h /var/lib/jenkins

ls -lah /var/lib/jenkins

systemctl status jenkins

systemctl is-enabled jenkins

systemctl is-active jenkins


Scenario 2: New Server + New EBS ( without Jenkins installed)
-------------------------------------------------------------

systemctl status jenkins
# expected: Active: active (running)

systemctl is-active jenkins
# Expected: active

systemctl is-enabled jenkins
# expected: enabled

lsblk
# Expected example: nvme1n1        30G disk

lsblk -f
# expected: nvme1n1     ext4   yyyy-yyyy

findmnt /var/lib/jenkins
# expected: /var/lib/jenkins /dev/nvme1n1   ext4   rw,relatime

mountpoint /var/lib/jenkins
# expected: /var/lib/jenkins is a mountpoint

df -h /var/lib/jenkins
# expected: /dev/nvme1n1     30G  500M   29G   2% /var/lib/jenkins

findmnt -no SOURCE,FSTYPE,UUID /var/lib/jenkins
# expected: /dev/nvme1n1 ext4   60f32899-d0e9-487b-b5d6-94f7fc8eefe4

# verify jenkins folder permissions
ls -lah /var/lib/jenkins

# Check whether Jenkins can write to its home directory:
sudo -u jenkins touch /var/lib/jenkins/test-file
# verify
ls -l /var/lib/jenkins/test-file
# remove test file
rm -f /var/lib/jenkins/test-file

# Check Java:
java -version

# mounting after reboot
cat /etc/fstab
findmnt --verify --verbose

systemctl cat jenkins
#verify below 2 lines
[Unit]
RequiresMountsFor=/var/lib/jenkins

sudo reboot

#Verify after rebooting:
findmnt /var/lib/jenkins
# expected: EBS automatically mounted.
systemctl status jenkins
# expected: Jenkins automatically started.
systemctl is-active jenkins
# expected: Jenkins service active.
systemctl is-enabled jenkins
# expected: Jenkins service enabled.

# EBS storage
df -h /var/lib/jenkins

# Automatic mount configuration
grep '/var/lib/jenkins' /etc/fstab





