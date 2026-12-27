---
# Salt state for a Windows machine that runs the adodbapi tests, for pywin32 and adodbapi-net.
# Kept apart from pywin32_build_machine.sls, because pywin32's main tests need no databases:
# apply both to one machine to build pywin32 and run all of its tests.
#
# So far: SQL Server LocalDB and its OLE DB driver, uv, and the Pythons that uv installs
# for the user who runs the tests (see uv_pythons.sls).
# Still to come: full SQL Server, MariaDB and PostgreSQL servers and their ODBC drivers,
# and the test databases and logins that the CI workflows create.
#
# Pillar:
#   my_windows_user  -- the Windows user who runs the tests (required)
#   uv_pythons       -- Python versions for uv to install, default: all that pywin32's CI tests
#
# Masterless, from a checkout of salt-bevy on the machine itself:
#   salt-call --local --file-root=<checkout>\bevy_srv\salt state.apply developer.adodbapi_test_machine pillar="{'my_windows_user': 'owner', 'uv_pythons': ['3.14t']}"
#
{% if grains['os'] != 'Windows' %}
sorry_Windows_only:
  test.fail_without_changes:
    - name: 'Sorry: this state is for Windows only'
    - failhard: True
{% else %}

include:
  - windows.install_chocolatey
  - developer.uv_pythons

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

{% endif %} {# Windows #}
...
