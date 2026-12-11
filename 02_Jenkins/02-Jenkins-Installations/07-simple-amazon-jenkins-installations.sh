#!/bin/bash
set -euxo pipefail

# Verify root privileges
if [ "$EUID" -ne 0 ]; then
    echo "Please run this script as root"
    exit 1
fi

dnf update -y
dnf install -y wget git fontconfig java-21-amazon-corretto
java -version
sudo wget -O /etc/yum.repos.d/jenkins.repo \
    https://pkg.jenkins.io/rpm-stable/jenkins.repo
rpm --import \
    https://pkg.jenkins.io/rpm-stable/jenkins.io-2026.key
dnf makecache -y
dnf install -y jenkins
#cat > /tmp/jenkins-service <<'EOF'
#jenkins ALL=(root) NOPASSWD: /usr/bin/systemctl start jenkins, /usr/bin/systemctl stop jenkins, /usr/bin/systemctl restart jenkins, /usr/bin/systemctl status jenkins, /usr/bin/systemctl status jenkins --no-pager, /usr/bin/systemctl enable jenkins, /usr/bin/systemctl disable jenkins, /usr/bin/systemctl is-enabled jenkins, /usr/bin/systemctl is-active jenkins
#EOF
#chmod 440 /tmp/jenkins-service
#visudo -cf /tmp/jenkins-service
#install -o root -g root -m 0440 /tmp/jenkins-service /etc/sudoers.d/jenkins-service
#rm -f /tmp/jenkins-service
systemctl daemon-reload
sudo mkdir -p /var/tmp_disk
sudo chmod 1777 /var/tmp_disk
sudo mount --bind /var/tmp_disk /tmp
grep -q "^/var/tmp_disk /tmp" /etc/fstab || \
echo "/var/tmp_disk /tmp none bind 0 0" >> /etc/fstab
sudo systemctl mask tmp.mount
df -h /tmp
/usr/bin/systemctl start jenkins
/usr/bin/systemctl enable jenkins
/usr/bin/systemctl status jenkins --no-pager
/usr/bin/systemctl is-enabled jenkins
/usr/bin/systemctl is-active jenkins



Verify after jenkins installation
=================================
echo "========== OS VERSION =========="
cat /etc/os-release

echo "========== JAVA VERSION =========="
java -version

echo "========== JENKINS PACKAGE VERSION =========="
rpm -q jenkins

echo "========== JENKINS PROCESS =========="
ps -eo user,pid,cmd | grep '[j]enkins'

echo "========== JENKINS PORT 8080 =========="
sudo ss -lntp | grep ':8080'

echo "========== SERVICE STATUS =========="
sudo systemctl status jenkins --no-pager

echo "========== ENABLED STATUS =========="
sudo systemctl is-enabled jenkins

echo "========== ACTIVE STATUS =========="
sudo systemctl is-active jenkins

echo "========== INITIAL ADMIN PASSWORD =========="
sudo cat /var/lib/jenkins/secrets/initialAdminPassword



Run below when troubleshooting
==============================
# Inspect Jenkins service configuration
sudo systemctl cat jenkins

# Display last 50 log entries
sudo journalctl -u jenkins -n 50 --no-pager

# Follow live Jenkins logs
sudo journalctl -u jenkins -f

# List running services
systemctl list-units --type=service --state=running

# Check disk space
df -h

# Check memory
free -h

# Check listening ports
sudo ss -lntp

# Check Jenkins service status
sudo systemctl status jenkins --no-pager
