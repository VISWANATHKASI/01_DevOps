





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
