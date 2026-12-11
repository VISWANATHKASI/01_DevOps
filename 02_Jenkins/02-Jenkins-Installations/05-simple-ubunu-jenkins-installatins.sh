
#!/bin/bash
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive

# Verify root privileges
if [ "$EUID" -ne 0 ]; then
    echo "Please run this script as root"
    exit 1
fi

apt-get update
apt-get install -y wget git fontconfig openjdk-21-jre
mkdir -p /etc/apt/keyrings
wget -O /etc/apt/keyrings/jenkins-keyring.asc \
  https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc]" \
  https://pkg.jenkins.io/debian-stable binary/ | tee \
  /etc/apt/sources.list.d/jenkins.list > /dev/null
apt-get update -y
apt-get install -y jenkins
#cat > /tmp/jenkins-service <<'EOF'
#jenkins ALL=(root) NOPASSWD: /usr/bin/systemctl start jenkins, /usr/bin/systemctl stop jenkins, /usr/bin/systemctl restart jenkins, /usr/bin/systemctl status jenkins, /usr/bin/systemctl status jenkins --no-pager, /usr/bin/systemctl enable jenkins, /usr/bin/systemctl disable jenkins, /usr/bin/systemctl is-enabled jenkins, /usr/bin/systemctl is-active jenkins
#EOF
#chmod 440 /tmp/jenkins-service
#visudo -cf /tmp/jenkins-service
#install -o root -g root -m 0440 /tmp/jenkins-service /etc/sudoers.d/jenkins-service
#rm -f /tmp/jenkins-service
/usr/bin/systemctl start jenkins
/usr/bin/systemctl enable jenkins
/usr/bin/systemctl status jenkins --no-pager
/usr/bin/systemctl is-enabled jenkins
/usr/bin/systemctl is-active jenkins



Verify after jenkins installation
=================================
# echo "Java Version:"
java -version

# echo "Jenkins Version:"
jenkins --version

# Check Jenkins process owner
ps -eo user,pid,cmd | grep '[j]enkins'

# Check Jenkins port 8080
sudo ss -lntp | grep ':8080'

# Validate sudoers configuration
# sudo visudo -c

# Check Jenkins service status
sudo systemctl status jenkins --no-pager

# Check Jenkins startup status
sudo systemctl is-enabled jenkins

# Check Jenkins active status
sudo systemctl is-active jenkins


Run below when troubleshooting
==============================
# Inspect service configuration
sudo systemctl cat jenkins

# Check recent logs:
sudo journalctl -u jenkins -n 50

# Follow live logs:
sudo journalctl -u jenkins -f

# Check system services
systemctl list-units --type=service --state=running

