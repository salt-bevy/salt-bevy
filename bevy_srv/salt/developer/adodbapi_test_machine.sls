---
# Salt state for a Windows machine that runs the adodbapi tests, for pywin32 and adodbapi-net.
# Kept apart from pywin32_build_machine.sls, because pywin32's main tests need no databases:
# apply both to one machine to build pywin32 and run all of its tests.
#
# The database engines, drivers, test databases and logins of pywin32's
# .github/workflows/adodbapi_test.yaml; SQL Server LocalDB; and uv and its Pythons, for the
# user who runs the tests (see uv_pythons.sls).
#
# The logins have well-known passwords, and are for this machine only: SQL Server is installed
# with TCP off, and PostgreSQL's and MariaDB's logins are refused from other machines.
#
# To run the tests with a 64 bit Python (use 32 for a 32 bit one), in pywin32's adodbapi\test:
#   call C:\adodbapi_test\adodbapi_test_env.bat 64
#   python adodbapitest.py --all --strict
#
# Pillar:
#   my_windows_user  -- the Windows user who runs the tests (required)
#   uv_pythons       -- Python versions for uv to install, default: all that pywin32's CI tests
#   adodbapi_test_servers  -- which servers to install, default ['mssql', 'mysql', 'pg'];
#                             [] for none, to use LocalDB and servers elsewhere
#
# Masterless, from a checkout of salt-bevy on the machine itself:
#   salt-call --local --file-root=<checkout>\bevy_srv\salt state.apply developer.adodbapi_test_machine pillar="{'my_windows_user': 'owner', 'uv_pythons': ['3.14t']}"
#
{% set servers = salt['pillar.get']('adodbapi_test_servers', ['mssql', 'mysql', 'pg']) %}
{% set dir = 'C:/adodbapi_test' %}
{% set ps = 'powershell -NoProfile -ExecutionPolicy Bypass' %}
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

# ---------- the other drivers, 32 and 64 bit ----------
psqlodbc:
  chocolatey.installed:
    - require:
      - install_chocolatey

mysql.odbc:  # 64 bit only
  chocolatey.installed:
    - require:
      - install_chocolatey

{{ dir }}:
  file.directory: []

# Not in Chocolatey, or its link is dead: the same files and hashes as pywin32's
# .github/workflows/install-adodbapi-drivers.py. 8.0 is the last series with a 32 bit driver.
mysql_odbc_32:
  file.managed:
    - name: {{ dir }}/mysql-connector-odbc-win32.msi
    - source: https://cdn.mysql.com/archives/mysql-connector-odbc-8.0/mysql-connector-odbc-8.0.46-win32.msi
    - source_hash: sha256=710bd00850a67f07ebb5249142d872468352bfdd0878277e2bf39ea0129facc0
    - require:
      - file: {{ dir }}
  cmd.run:
    - name: msiexec /i "{{ dir | replace('/', '\\') }}\mysql-connector-odbc-win32.msi" /quiet /norestart
    - unless: {{ ps }} -Command "if (Get-OdbcDriver -Platform 32-bit -Name 'MySQL ODBC * Unicode Driver' -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }"
    - success_retcodes: [0, 3010]
    - require:
      - file: mysql_odbc_32
      - chocolatey: mysql.odbc  # brings the Visual C++ runtime

# The 64 bit OLE DB provider for Access. Windows has one for 32 bit programs (Jet).
access_database_engine:
  file.managed:
    - name: {{ dir }}/accessdatabaseengine_X64.exe
    - source: https://download.microsoft.com/download/3/5/C/35C84C36-661A-44E6-9324-8786B8DBE231/accessdatabaseengine_X64.exe
    - source_hash: sha256=04e96c9f1a1f7d251a88aececf1dc10ff65950392787427c00814a43308003de
    - require:
      - file: {{ dir }}
  cmd.run:
    - name: {{ dir | replace('/', '\\') }}\accessdatabaseengine_X64.exe /quiet /norestart
    - unless: reg query HKCR\Microsoft.ACE.OLEDB.16.0 /reg:64 || reg query HKCR\Microsoft.ACE.OLEDB.12.0 /reg:64
    - success_retcodes: [0, 3010]
    - require:
      - file: access_database_engine

# ---------- the servers ----------
{% if 'mssql' in servers %}
# The Developer edition. Administrators, Salt included, log in as themselves. Nothing uses the
# "sa" password, which setup demands because the test login is not a Windows one.
sql-server-2025:
  chocolatey.installed:
    - package_args: >-
        /IGNOREPENDINGREBOOT /SECURITYMODE:SQL /SAPWD:Aa1-{{ salt['random.get_str'](24, punctuation=False) }}
        /SQLSYSADMINACCOUNTS:BUILTIN\Administrators
    - execution_timeout: '7200'
    - unless: sc query MSSQLSERVER
    - require:
      - install_chocolatey
{% endif %}
{% if 'mysql' in servers %}
mariadb.install:
  chocolatey.installed:
    - require:
      - install_chocolatey
{% endif %}
{% if 'pg' in servers %}
postgresql18:
  chocolatey.installed:
    - package_args: /Password:adotest-postgres
    - require:
      - install_chocolatey
{% endif %}

# ---------- the test databases and logins, and the settings which find them ----------
{{ dir }}/adodbapi_test_env.bat:
  file.managed:
    - source: salt://developer/files/adodbapi_test_env.bat
    - require:
      - file: {{ dir }}

{{ dir }}/adodbapi_test_databases.ps1:
  file.managed:
    - source: salt://developer/files/adodbapi_test_databases.ps1
    - require:
      - file: {{ dir }}

{% for engine, package in [('mssql', 'sql-server-2025'), ('mysql', 'mariadb.install'), ('pg', 'postgresql18')] if engine in servers %}
adodbapi_test_database_{{ engine }}:
  cmd.run:
    - name: {{ ps }} -File {{ dir }}/adodbapi_test_databases.ps1 {{ engine }}
    - unless: {{ ps }} -File {{ dir }}/adodbapi_test_databases.ps1 {{ engine }} -Check
    - require:
      - chocolatey: {{ package }}
      - file: {{ dir }}/adodbapi_test_databases.ps1
{% endfor %}

{% endif %} {# Windows #}
...
