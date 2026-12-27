@echo off
rem Points the adodbapi tests at this machine's own database servers. Run it in the same console:
rem   call adodbapi_test_env.bat 64      (or 32, to match the Python which runs the tests)
rem   python adodbapitest.py --all --strict
rem Installed by Salt: developer.adodbapi_test_machine.
if not "%1"=="64" if not "%1"=="32" (echo Say whether Python is 64 or 32 bit & exit /b 1)
set ADODBAPI_MSSQL_HOST=localhost
set ADODBAPI_MSSQL_DATABASE=adotest
set ADODBAPI_MSSQL_USER=adotestuser
set ADODBAPI_MSSQL_PASSWORD=Sq1234567-ci
set ADODBAPI_MYSQL_HOST=localhost
set ADODBAPI_MYSQL_PORT=3306
set ADODBAPI_MYSQL_DATABASE=adodbapitest
set ADODBAPI_MYSQL_USER=adotest
set ADODBAPI_MYSQL_PASSWORD=12345678
set ADODBAPI_PG_HOST=localhost
set ADODBAPI_PG_PORT=5432
set ADODBAPI_PG_DATABASE=adotest
set ADODBAPI_PG_USER=adotestuser
set ADODBAPI_PG_PASSWORD=12345678
set ADODBAPI_MYSQL_DRIVER=
set ADODBAPI_PG_DRIVER=
set ADODBAPI_ACCESS_PROVIDER=
for /f "delims=" %%d in ('powershell -NoProfile -Command "(Get-OdbcDriver -Platform %1-bit -Name 'MySQL ODBC * Unicode Driver' | Select-Object -First 1).Name"') do set ADODBAPI_MYSQL_DRIVER=%%d
for /f "delims=" %%d in ('powershell -NoProfile -Command "(Get-OdbcDriver -Platform %1-bit -Name 'PostgreSQL Unicode*' | Select-Object -First 1).Name"') do set ADODBAPI_PG_DRIVER=%%d
if "%1"=="64" for %%v in (12 16) do reg query HKCR\Microsoft.ACE.OLEDB.%%v.0 >nul 2>&1 && set ADODBAPI_ACCESS_PROVIDER=Microsoft.ACE.OLEDB.%%v.0
if not defined ADODBAPI_MYSQL_DRIVER (echo No %1-bit MySQL ODBC driver & exit /b 1)
if not defined ADODBAPI_PG_DRIVER (echo No %1-bit PostgreSQL ODBC driver & exit /b 1)
echo MySQL driver: %ADODBAPI_MYSQL_DRIVER%; PostgreSQL driver: %ADODBAPI_PG_DRIVER%; Access provider: %ADODBAPI_ACCESS_PROVIDER%
exit /b 0
