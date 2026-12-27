---
# salt state file for removing a second minion

{% set other_minion = salt['config.get']('additional_minion_tag') or '' %}
{% set other_minion = "" if other_minion in ["None", "none"] else other_minion %}

{% if other_minion == '' %}
# additional_minion_tag is empty: this is the main minion's config, so the
# states below would stop salt-minion itself. Run with the second minion's
# config instead: salt-call --config-dir=/etc/salt2 ... (or the "salt2" alias).
refuse_to_remove_main_minion:
  test.fail_without_changes:
    - name: "additional_minion_tag is empty, so this is the main salt-minion: not removing it. Use --config-dir=/etc/salt2 (the salt2 command)."
{% else %}

systemctl_stop{{ other_minion }}:
  service.dead:
    - name: salt{{ other_minion }}-minion
    - enable: false
    - init_delay: 4

remove_salt{{ other_minion }}_call_command:
  file.blockreplace:
    - name: /etc/bash.bashrc
    - marker_start: '# v v v v v v  added by Salt  v v v v v v ( -- Do not edit or remove this line -- )'
    - marker_end:   '# ^ ^ ^ ^ ^ ^  added by Salt  ^ ^ ^ ^ ^ ^ ( -- Do not edit or remove this line -- )'
    - content: '# Working code here has been removed.'
{% endif %}
...
