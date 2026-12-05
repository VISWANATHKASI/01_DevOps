
# Linux Wheel Group Management
In Linux, the `wheel` group is a special group used to grant users administrative privileges through `sudo`.
Instead of adding sudo permissions individually in the `/etc/sudoers` file, you can add users to the `wheel` group.

Note:
- `wheel` is commonly used in Amazon Linux, RHEL, CentOS, and Fedora.
- Ubuntu and Debian generally use the `sudo` group instead.


## 1. Verify Whether the Wheel Group Is Enabled
grep wheel /etc/sudoers
# expected output: %wheel ALL=(ALL) ALL

### If the Rule Is Commented
# %wheel ALL=(ALL) ALL

To enable it: Remove the `#` symbol:
sudo visudo
%wheel ALL=(ALL) ALL


Save and exit.
# Press Ctrl + O (Save).
# Press Enter (Confirm filename).
# Press Ctrl + X (Exit).

# Verify Sudo Permissions

# Validate sudoers configuration
visudo -c
# expected output: /etc/sudoers: parsed OK




## 2. Add a User to the Wheel Group
sudo usermod -aG wheel viswa

### Command Explanation

usermod --> Modifies an existing Linux user account.
-a` --> Appends the user to additional groups without removing existing supplementary groups. 
-G` -->  Specifies the supplementary groups.
wheel --> Group that provides sudo privileges.
viswa --> Username to be added

Note: Always use `-aG` instead of `-G` alone. Using `-G` without `-a` can remove the user from other supplementary groups.



## 3. Verify the User's Group Membership
groups viswa
# Expected output: viswa : viswa wheel

#You can also verify using:
id viswa
# Example output: uid=1001(viswa) gid=1001(viswa) groups=1001(viswa),10(wheel)


## 4. Verify Sudo Access

sudo -l

# Test sudo access:
sudo whoami
# Expected output: root



# Remove a User from the Wheel Group
If you want to revoke sudo privileges from the user `viswa`, remove the user from the `wheel` group.

## 1. Remove User from the Wheel Group
sudo gpasswd -d viswa wheel

# Example output: Removing user viswa from group wheel

### Command Explanation
gpasswd --> Manages Linux group membership.
-d --> Deletes a user from a group.
viswa -->  Username to remove. 
wheel --> Group from which the user is removed.


## 2. Verify Group Membership
groups viswa
# Expected output: viswa : viswa

## 3. Verify Sudo Access Is Removed
su - viswa

sudo -l




Terminate existing sessions
===========================
# Check active sessions
who


# Terminate all sessions belonging to viswa
loginctl terminate-user viswa    --> This terminates all processes and login sessions for viswa.






Key Takeaways :
=============
1. The `wheel` group is commonly used to manage sudo privileges in RHEL-based Linux distributions.
2. `%wheel ALL=(ALL) ALL` grants full sudo privileges to wheel group members.
3. Use `usermod -aG wheel username` to add a user to the wheel group.
4. Use `gpasswd -d username wheel` to remove a user from the wheel group.
5. Always verify group membership using `groups username` or `id username`.
6. Use `sudo -l` to check sudo permissions.
7. Removing a user from the wheel group does not remove other individually assigned sudo permissions.
8. Follow the principle of least privilege when granting administrative access.
