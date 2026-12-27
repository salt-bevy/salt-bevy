---
# salt state file for removing a second minion
#
# Removes everything configure_bevy_member made for a second ("bevy") minion
# on a Linux workstation that is also a minion of another master: the
# salt<tag>-minion service and its unit file, /etc/salt<tag>, its keys, socket
# directory, pid and log files, and the salt<tag> command in /etc/bash.bashrc.
# It also resets second_minion_id and additional_minion_tag in
# /etc/salt-bevy/my_settings.conf and drops the second master's address
# (second_master_url, or my_master_url if saved before 2026-12-27), so a later
# join-bevy neither offers the second minion again nor points the main minion
# at the second master. Safe to run again: the second time, nothing changes.
#
# The tag comes from pillar second_minion_tag (remove-second-minion.sh passes
# it) or from the minion's own additional_minion_tag (running as
# "salt2 state.apply remove_second_minion"). It is never empty: an empty tag
# would mean the main salt-minion, which this state refuses to touch.
# The bevy master still holds this minion's key: delete it there.

{% set other_minion = pillar.get('second_minion_tag') or salt['config.get']('additional_minion_tag') or '' %}
{% set other_minion = other_minion | string %}
{% set other_minion = "" if other_minion in ["None", "none"] else other_minion %}
{% set settings_file = '/etc/salt-bevy/my_settings.conf' %}
{% set bashrc_start = '# v v v v v v  added by Salt  v v v v v v ( -- Do not edit or remove this line -- )' %}

{% if other_minion == '' %}
# The tag is empty: this is the main minion, so the states below would stop
# salt-minion itself. Use remove-second-minion.sh, or the second minion's own
# config: salt-call --config-dir=/etc/salt2 ... (the "salt2" alias).
refuse_to_remove_main_minion:
  test.fail_without_changes:
    - name: "additional_minion_tag is empty, so this is the main salt-minion: not removing it. Use remove-second-minion.sh, or --config-dir=/etc/salt2 (the salt2 command)."
{% else %}

{# The minion ID the bevy master knows this machine by, for the reminder at the end #}
{% set second_id = namespace(value='') %}
{% if salt['file.file_exists'](settings_file) %}
  {% set my_settings = salt['file.read'](settings_file) | load_yaml %}
  {% set second_id.value = ((my_settings or {}).get('second_minion_id') or '') | string %}
{% endif %}

systemctl_stop{{ other_minion }}:
  service.dead:
    - name: salt{{ other_minion }}-minion
    - enable: false
    - init_delay: 4
    - onlyif: test -e /etc/systemd/system/salt{{ other_minion }}-minion.service

remove_salt{{ other_minion }}_minion_unit:
  file.absent:
    - name: /etc/systemd/system/salt{{ other_minion }}-minion.service
    - require:
      - service: systemctl_stop{{ other_minion }}

reload_systemd_after_salt{{ other_minion }}_removal:
  cmd.run:
    - name: systemctl daemon-reload; systemctl reset-failed salt{{ other_minion }}-minion.service 2>/dev/null; true
    - onchanges:
      - file: remove_salt{{ other_minion }}_minion_unit

{# The second minion's own paths, as bevy_master/files/02_configure_bevy_member.conf.jinja sets them #}
{% for path in ['/etc/salt' ~ other_minion,
                '/etc/salt/pki/minion' ~ other_minion,
                '/var/run/salt-minion' ~ other_minion,
                '/var/run/salt-minion' ~ other_minion ~ '.pid',
                '/var/log/salt/minion' ~ other_minion] %}
remove_salt{{ other_minion }}_{{ path }}:
  file.absent:
    - name: {{ path }}
    - require:
      - service: systemctl_stop{{ other_minion }}
{% endfor %}

remove_salt{{ other_minion }}_call_command:
  file.blockreplace:
    - name: /etc/bash.bashrc
    - marker_start: '{{ bashrc_start }}'
    - marker_end:   '# ^ ^ ^ ^ ^ ^  added by Salt  ^ ^ ^ ^ ^ ^ ( -- Do not edit or remove this line -- )'
    - content: '# Working code here has been removed.'
    - onlyif: grep -qF -- '{{ bashrc_start }}' /etc/bash.bashrc

forget_second_minion_id:
  file.replace:
    - name: {{ settings_file }}
    - pattern: "^second_minion_id:.*$"
    - repl: "second_minion_id: 'None'"
    - ignore_if_missing: True

forget_additional_minion_tag:
  file.replace:
    - name: {{ settings_file }}
    - pattern: "^additional_minion_tag:.*$"
    - repl: "additional_minion_tag: ''"
    - ignore_if_missing: True

{# The second minion's master: second_master_url, or my_master_url when it was saved
   before 2026-12-27 (when a second minion existed, my_master_url always held its master). #}
{% set legacy = namespace(value=False) %}
{% if salt['file.file_exists'](settings_file) %}
  {% set my_settings = salt['file.read'](settings_file) | load_yaml %}
  {% set legacy.value = 'second_master_url' not in (my_settings or {}) and
                        ((my_settings or {}).get('additional_minion_tag') or '') | string not in ['', 'None', 'none'] %}
{% endif %}
forget_second_master_url:
  file.replace:
    - name: {{ settings_file }}
    - pattern: "^{{ 'my_master_url' if legacy.value else 'second_master_url' }}:.*\\n?"
    - repl: ""
    - ignore_if_missing: True
    - require_in:
      - file: forget_additional_minion_tag

{% if second_id.value not in ['', 'None', 'none'] %}
remind_to_delete_key_on_bevy_master:
  test.show_notification:
    - text: "The bevy master still has this machine's key: on the master, run  salt-key -d {{ second_id.value }}"
{% endif %}
{% endif %}
...
