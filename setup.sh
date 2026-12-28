#!/bin/sh
# Run as root: setup.sh <user>
# Lets that user run exactly these two pmset commands without a password.
set -eu

rule=$(mktemp)
trap 'rm -f "$rule"' EXIT
cat > "$rule" <<EOF
# Installed by Agent Mode.app
$1 ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1
EOF

# A malformed file in sudoers.d can break sudo, so check it before installing.
/usr/sbin/visudo -cqf "$rule"
/usr/bin/install -o root -g wheel -m 0440 "$rule" /etc/sudoers.d/agent-mode
