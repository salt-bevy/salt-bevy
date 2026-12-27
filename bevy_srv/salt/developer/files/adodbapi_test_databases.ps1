# Creates the databases and logins that the adodbapi tests use, on this machine's own servers.
# Installed and run by Salt: developer.adodbapi_test_machine.
#   adodbapi_test_databases.ps1 <mssql|mysql|pg> [-Check]
# -Check only tries the test login, and exits 0 if it works.
param([Parameter(Mandatory)][ValidateSet('mssql', 'mysql', 'pg')][string]$Engine, [switch]$Check)
$ErrorActionPreference = 'Stop'

function Invoke-Sql([string]$login, [string]$database, [string]$sql) {
    $c = New-Object System.Data.SqlClient.SqlConnection "Data Source=localhost;Initial Catalog=$database;$login;Connect Timeout=15"
    $c.Open()
    try { $q = $c.CreateCommand(); $q.CommandText = $sql; $q.ExecuteScalar() } finally { $c.Close() }
}
function Find-Program([string]$pattern) {
    $found = Get-ChildItem $pattern -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
    if (-not $found) { throw "not found: $pattern" }
    $found.FullName
}
function Invoke-Client([string]$exe, [string[]]$arguments, [string]$sql) {
    # SQL goes through stdin: Windows PowerShell 5 loses quotes in the arguments of a program.
    # Merging stderr would make 'Stop' treat any warning as an error.
    $ErrorActionPreference = 'Continue'
    $sql | & $exe @arguments
    if ($LASTEXITCODE) { throw "$exe exited with $LASTEXITCODE" }
}

try {
    switch ($Engine) {
        'mssql' {
            $test = 'User ID=adotestuser;Password=Sq1234567-ci'
            if (-not $Check) {
                $admin = 'Integrated Security=SSPI'
                Invoke-Sql $admin 'master' "IF DB_ID('adotest') IS NULL CREATE DATABASE adotest"
                Invoke-Sql $admin 'master' "IF SUSER_ID('adotestuser') IS NULL CREATE LOGIN adotestuser WITH PASSWORD = 'Sq1234567-ci', CHECK_POLICY = OFF"
                Invoke-Sql $admin 'adotest' "IF USER_ID('adotestuser') IS NULL CREATE USER adotestuser FOR LOGIN adotestuser; ALTER ROLE db_owner ADD MEMBER adotestuser"
            }
            if ((Invoke-Sql $test 'adotest' "SELECT IS_MEMBER('db_owner')") -ne 1) { throw 'adotestuser is not db_owner' }
        }
        'mysql' {
            $client = Find-Program "$env:ProgramFiles\MariaDB*\bin\mariadb.exe"
            if (-not $Check) {
                # MariaDB's installer gives root no password, and lets it log in from this machine only
                Invoke-Client $client @('--no-defaults', '-u', 'root', '-h', 'localhost') @'
CREATE DATABASE IF NOT EXISTS adodbapitest;
CREATE USER IF NOT EXISTS 'adotest'@'localhost' IDENTIFIED BY '12345678';
GRANT ALL PRIVILEGES ON adodbapitest.* TO 'adotest'@'localhost';
'@
            }
            Invoke-Client $client @('--no-defaults', '-u', 'adotest', '-p12345678', '-h', 'localhost', 'adodbapitest') 'SELECT 1;' | Out-Null
        }
        'pg' {
            $client = Find-Program "$env:ProgramFiles\PostgreSQL\*\bin\psql.exe"
            $options = @('-X', '-q', '-w', '-v', 'ON_ERROR_STOP=1', '-h', 'localhost')
            if (-not $Check) {
                $env:PGPASSWORD = 'adotest-postgres'  # given to the installer by the state
                Invoke-Client $client ($options + @('-U', 'postgres', '-d', 'postgres')) @'
SELECT 'CREATE USER adotestuser WITH PASSWORD ''12345678''' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'adotestuser') \gexec
SELECT 'CREATE DATABASE adotest OWNER adotestuser' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'adotest') \gexec
'@
            }
            $env:PGPASSWORD = '12345678'
            Invoke-Client $client ($options + @('-U', 'adotestuser', '-d', 'adotest')) 'SELECT 1;' | Out-Null
        }
    }
} catch { Write-Output "${Engine}: $_"; exit 1 }
Write-Output "${Engine}: the test login works"
exit 0
