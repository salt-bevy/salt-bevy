#!/usr/bin/env bash
# Removes this workstation's second (bevy) Salt minion completely: the
# salt<tag>-minion service and unit file, /etc/salt<tag>, its keys, socket, pid
# and log files, the salt<tag> command in /etc/bash.bashrc, and its entries in
# /etc/salt-bevy/my_settings.conf (including the second master's address).
# The main salt-minion is not touched.
# Safe to run again; the second time, nothing changes.
#
# Usage: remove-second-minion.sh [tag]     (tag defaults to 2: /etc/salt2, salt2-minion)
#
# The tag goes to the state as pillar second_minion_tag. Without it, run with
# the main config, the state once took the tag as "" and stopped the main
# salt-minion; it now refuses an empty tag.
set -euo pipefail

tag="${1:-2}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! [[ "$tag" =~ ^[0-9A-Za-z]+$ ]]; then
    echo "The tag must be letters or digits, like 2 (an empty tag would be the main salt-minion)." >&2
    exit 1
fi

echo "This script will remove the salt${tag}-minion (config /etc/salt${tag}) from your workstation."
echo "The main salt-minion is not touched."
echo "Do you wish to remove it?"
select yn in "Yes" "No"; do
    case $yn in
        Yes ) echo "working..."
              sudo salt-call --local --file-root="$here/bevy_srv/salt" --log-level=warning \
                  state.apply remove_second_minion pillar="{'second_minion_tag': '${tag}'}"
              break;;
        No ) exit;;
    esac
done
