#!/bin/sh
# Copies this tree to the Mac VM and runs tools/mac-diff.sh there under a shared lock (no GUI).
cd "$(dirname "$0")/.." || exit 1
M="ssh -o BatchMode=yes -o ConnectTimeout=8 -p 2229 -i $HOME/fbsd-vm/id_ed25519 -o IdentitiesOnly=yes alex@localhost"
exec flock -s /tmp/macvm.lock sh -c "tar czf - src test tools | $M 'mkdir -p /tmp/uif-agent/tree && cd /tmp/uif-agent/tree && rm -rf src test tools && tar xzf -' && $M 'cd /tmp/uif-agent/tree && sh tools/mac-diff.sh $*'"
