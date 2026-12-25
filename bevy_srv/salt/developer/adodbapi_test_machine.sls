---
# Salt state for a Windows machine that runs the adodbapi tests, for pywin32 and adodbapi-net.
# A first step toward a full pywin32 build machine (see pywin32_build_machine.sls).
#
# So far: SQL Server LocalDB and its OLE DB driver, uv, and the Pythons that uv installs
# for the user who runs the tests.
# Still to come: full SQL Server, MariaDB and PostgreSQL servers and their ODBC drivers,
# and the test databases and logins that the CI workflows create.
#
# Pillar:
#   my_windows_user        -- the Windows user who runs the tests (required)
#   adodbapi_test_pythons  -- Python versions for uv to install, default ['3.14t']
#
# Masterless, from a checkout of salt-bevy on the machine itself:
#   salt-call --local --file-root=<checkout>\bevy_srv\salt state.apply developer.adodbapi_test_machine pillar="{'my_windows_user': 'owner'}"
#
{% set user = salt['pillar.get']('my_windows_user', '') %}
{% set uv = 'C:/ProgramData/chocolatey/bin/uv.exe' %}
{% if grains['os'] != 'Windows' %}
sorry_Windows_only:
  test.fail_without_changes:
    - name: 'Sorry: this state is for Windows only'
    - failhard: True
{% elif not user %}
need_my_windows_user:
  test.fail_without_changes:
    - name: 'Set the pillar my_windows_user to the Windows user who runs the tests'
    - failhard: True
{% else %}

include:
  - windows.install_chocolatey

# SQL Server Express LocalDB: each user gets an automatic instance, (localdb)\MSSQLLocalDB,
# which the adodbapi tests use when no SQL Server host is set.
sqllocaldb:
  chocolatey.installed:
    - require:
      - install_chocolatey

# The OLE DB provider adodbapi uses for SQL Server. Some machines have it from another installer.
msoledbsql:
  chocolatey.installed:
    - unless: powershell -NoProfile -Command "if (Test-Path Registry::HKEY_CLASSES_ROOT\MSOLEDBSQL) { exit 0 } else { exit 1 }"
    - require:
      - install_chocolatey

uv:
  chocolatey.installed:
    - require:
      - install_chocolatey

{% for python in salt['pillar.get']('adodbapi_test_pythons', ['3.14t']) %}
uv_python_{{ python }}:
  cmd.run:
    - name: '{{ uv }} python install {{ python }}'
    - runas: {{ user }}
    - unless: '{{ uv }} python find {{ python }}'
    - require:
      - uv
{% endfor %}
{% endif %} {# Windows and user #}
...
