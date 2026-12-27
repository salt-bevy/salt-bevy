---
# Salt state for installing uv, and the Pythons that uv provides, on a Windows machine.
# Included by developer.pywin32_build_machine and developer.adodbapi_test_machine.
#
# uv installs Pythons for one user, separate from any other Python on the machine.
#
# Pillar:
#   my_windows_user  -- the Windows user who will use the Pythons (required)
#   uv_pythons       -- the versions to install, written like '3.14', '3.14t' (free-threaded),
#                       '3.14-x86' (32 bit) or '3.14t-x86'.
#                       default: those which pywin32's .github/workflows/main.yml tests on x64 and x86
#
{% set user = salt['pillar.get']('my_windows_user', '') %}
{% set uv = 'C:/ProgramData/chocolatey/bin/uv.exe' %}
{% set script = 'C:/ProgramData/salt-bevy/uv_pythoncore.py' %}
{% set ci_pythons = ['3.9', '3.10', '3.11', '3.12', '3.13', '3.14', '3.15', '3.13t', '3.14t', '3.15t',
                     '3.9-x86', '3.10-x86', '3.11-x86', '3.12-x86', '3.13-x86', '3.14-x86', '3.15-x86',
                     '3.13t-x86', '3.14t-x86', '3.15t-x86'] %}
{% if grains['os'] != 'Windows' %}
sorry_uv_pythons_Windows_only:
  test.fail_without_changes:
    - name: 'Sorry: this state is for Windows only'
    - failhard: True
{% elif not user %}
need_my_windows_user:
  test.fail_without_changes:
    - name: 'Set the pillar my_windows_user to the Windows user who will use the Pythons'
    - failhard: True
{% else %}

include:
  - windows.install_chocolatey

uv:
  chocolatey.installed:
    - require:
      - install_chocolatey

{{ script }}:
  file.managed:
    - source: salt://developer/files/uv_pythoncore.py
    - makedirs: True

{% for python in salt['pillar.get']('uv_pythons', ci_pythons) %}
{# uv's full name for it: a short one like "3.14" can also match a 32 bit or non-uv Python #}
{% set version = (python | string).replace('-x86', '') %}
{% set arch = 'x86' if (python | string).endswith('-x86') else 'x86_64' %}
{% set variant = '+freethreaded' if version.endswith('t') else '' %}
{% set key = 'cpython-' ~ version.rstrip('t') ~ variant ~ '-windows-' ~ arch ~ '-none' %}
uv_python_{{ python }}:
  cmd.run:
    - name: '{{ uv }} python install {{ key }}'
    - runas: {{ user }}
    - unless: '{{ uv }} python find --managed-python --no-python-downloads {{ key }}'
    - require:
      - uv
{% if version.rstrip('t').split('.')[1] | int < 11 %}
{# so that COM can start it inside another program: see the script #}
uv_pythoncore_{{ python }}:
  cmd.run:
    - name: '{{ uv }} run --no-project --managed-python --python {{ key }} {{ script }}'
    - runas: {{ user }}
    - unless: '{{ uv }} run --no-project --managed-python --python {{ key }} {{ script }} --check'
    - require:
      - file: {{ script }}
      - uv_python_{{ python }}
{% endif %}
{% endfor %}
{% endif %} {# Windows and user #}
...
