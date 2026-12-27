#!/usr/bin/env bash
# Removes this workstation's second (bevy) Salt minion: stops and disables
# salt<tag>-minion and takes its command out of /etc/bash.bashrc.
#
# Usage: remove-second-minion.sh [tag]     (tag defaults to 2: /etc/salt2, salt2-minion)
#
# The state runs with the second minion's own config (--config-dir=/etc/salt<tag>),
# where additional_minion_tag is set. Run with the default /etc/salt config, as
# this script once did, the tag is "" and the state stopped the main salt-minion.
set -euo pipefail

tag="${1:-2}"
config_dir="/etc/salt${tag}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -z "$tag" ]; then
    echo "The tag must not be empty: that would be the main salt-minion." >&2
    exit 1
fi
if [ ! -d "$config_dir" ]; then
    echo "No second minion here: $config_dir does not exist." >&2
    exit 1
fi

echo "This script will remove the salt${tag}-minion (config $config_dir) from your workstation."
echo "The main salt-minion is not touched."
echo "Do you wish to remove it?"
select yn in "Yes" "No"; do
    case $yn in
        Yes ) echo "working..."
              sudo salt-call --config-dir="$config_dir" --local --file-root="$here/bevy_srv/salt" \
                  --log-level=info state.apply remove_second_minion
              break;;
        No ) exit;;
    esac
done
