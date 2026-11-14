#!/bin/sh
# Takes the deploy user's one key from AUTHORIZED_KEY, then runs sshd on
# 2222 with new host keys, logging to stderr.
set -eu
install -d -m 700 -o devopsy -g devopsy /home/devopsy/.ssh
printf '%s\n' "$AUTHORIZED_KEY" >/home/devopsy/.ssh/authorized_keys
chown devopsy:devopsy /home/devopsy/.ssh/authorized_keys
chmod 600 /home/devopsy/.ssh/authorized_keys
ssh-keygen -A
exec /usr/sbin/sshd -D -e -p 2222
